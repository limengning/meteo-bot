# python-docx engine for the office-word MCP server: one JSON request on stdin, one JSON reply.
import copy
import json
import sys

from docx import Document
from docx.enum.style import WD_STYLE_TYPE
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.text.paragraph import Paragraph

W_P = qn('w:p')
W_TBL = qn('w:tbl')
W_SECTPR = qn('w:sectPr')
GUARD_TAGS = [
    qn('w:hyperlink'),
    qn('w:drawing'),
    qn('w:pict'),
    qn('w:object'),
    qn('w:fldSimple'),
    qn('w:fldChar'),
    qn('w:footnoteReference'),
    qn('w:endnoteReference'),
    qn('w:commentReference'),
]


class EngineError(Exception):
    pass


def block_elements(doc):
    return [child for child in doc.element.body if child.tag in (W_P, W_TBL)]


def paragraph_guarded(el):
    return any(el.find('.//' + tag) is not None for tag in GUARD_TAGS)


def table_preview(el, limit=200):
    cells = []
    for tc in el.findall('.//' + qn('w:tc')):
        cells.append(''.join(t.text or '' for t in tc.findall('.//' + qn('w:t'))))
    text = ' | '.join(cells)
    return text[:limit] + ('…' if len(text) > limit else '')


def cmd_read(req):
    doc = Document(req['path'])
    blocks = []
    for el in block_elements(doc):
        if el.tag == W_P:
            para = Paragraph(el, doc)
            blocks.append({
                'kind': 'paragraph',
                'style': para.style.name if para.style is not None else None,
                'text': para.text,
                'guarded': paragraph_guarded(el),
            })
        else:
            rows = el.findall(qn('w:tr'))
            cols = len(rows[0].findall(qn('w:tc'))) if rows else 0
            blocks.append({'kind': 'table', 'rows': len(rows), 'cols': cols,
                           'text': table_preview(el), 'guarded': False})
    styles = [s.name for s in doc.styles if s.type == WD_STYLE_TYPE.PARAGRAPH and s.name]
    return {'ok': True, 'blocks': blocks, 'styles': styles}


def elem_at(els, index, what):
    if not isinstance(index, int) or index < 0 or index >= len(els):
        raise EngineError(f'{what} index {index} out of range (document has {len(els)} blocks)')
    return els[index]


def set_paragraph_text(el, text):
    rpr = None
    for r in el.findall(qn('w:r')):
        found = r.find(qn('w:rPr'))
        if found is not None:
            rpr = copy.deepcopy(found)
            break
    for r in list(el):
        if r.tag == qn('w:r'):
            el.remove(r)
    run = OxmlElement('w:r')
    if rpr is not None:
        run.append(rpr)
    t = OxmlElement('w:t')
    t.set(qn('xml:space'), 'preserve')
    t.text = text
    run.append(t)
    el.append(run)


def make_paragraph(doc, style_name, text):
    p = OxmlElement('w:p')
    if style_name:
        style_id = None
        for s in doc.styles:
            if s.type == WD_STYLE_TYPE.PARAGRAPH and s.name == style_name:
                style_id = s.style_id
                break
        if style_id is None:
            raise EngineError(f'style not found: {style_name}')
        ppr = OxmlElement('w:pPr')
        pstyle = OxmlElement('w:pStyle')
        pstyle.set(qn('w:val'), style_id)
        ppr.append(pstyle)
        p.append(ppr)
    run = OxmlElement('w:r')
    t = OxmlElement('w:t')
    t.set(qn('xml:space'), 'preserve')
    t.text = text
    run.append(t)
    p.append(run)
    return p


def guard_or_raise(el, index, action):
    if paragraph_guarded(el):
        raise EngineError(
            f'block {index} contains a hyperlink, image, field or note; {action} it in Word instead'
        )


def cmd_save(req):
    doc = Document(req['path'])
    els = block_elements(doc)
    for op in req.get('ops', []):
        kind = op.get('type')
        if kind == 'set_text':
            index = op['index']
            el = elem_at(els, index, 'set_text')
            if el.tag != W_P:
                raise EngineError(f'block {index} is a table; set_text needs a paragraph')
            guard_or_raise(el, index, 'edit')
            set_paragraph_text(el, op['text'])
        elif kind == 'insert_paragraph':
            after = op['afterIndex']
            new_p = make_paragraph(doc, op.get('style'), op['text'])
            if after < 0:
                if els:
                    els[0].addprevious(new_p)
                else:
                    sectpr = doc.element.body.find(W_SECTPR)
                    if sectpr is not None:
                        sectpr.addprevious(new_p)
                    else:
                        doc.element.body.append(new_p)
                els.insert(0, new_p)
            else:
                target = elem_at(els, after, 'insert_paragraph')
                target.addnext(new_p)
                els.insert(after + 1, new_p)
        elif kind == 'delete_block':
            index = op['index']
            el = elem_at(els, index, 'delete_block')
            if el.tag != W_P:
                raise EngineError(f'block {index} is a table; this version cannot delete tables')
            guard_or_raise(el, index, 'edit')
            el.getparent().remove(el)
            els.pop(index)
        else:
            raise EngineError(f'unknown op type: {kind}')
    tmp = req['tmp']
    doc.save(tmp)
    reopened = Document(tmp)
    if len(block_elements(reopened)) != len(els):
        raise EngineError('reopened document block count does not match the edited document')
    return {'ok': True, 'blockCount': len(els)}


def main():
    try:
        # Bytes in/out with explicit UTF-8: the frozen engine must not depend on console
        # encodings or PYTHONIOENCODING reaching the text-io layer.
        raw = sys.stdin.buffer.read()
        req = json.loads(raw.decode('utf-8') or '{}')
        action = req.get('action')
        if action == 'read':
            out = cmd_read(req)
        elif action == 'save':
            out = cmd_save(req)
        else:
            out = {'ok': False, 'error': f'unknown action: {action}'}
    except Exception as e:  # noqa: BLE001 - one JSON reply per run, errors ride the reply
        out = {'ok': False, 'error': str(e)}
    sys.stdout.buffer.write(json.dumps(out, ensure_ascii=False).encode('utf-8'))


if __name__ == '__main__':
    main()
