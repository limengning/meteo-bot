# PyInstaller spec for the word engine: onedir build of server/engine.py.
# Build: server/engine-build/build.sh (per-platform; CI matrix runs it on each OS).
import os

a = Analysis(
    [os.path.join(SPECPATH, '..', 'engine.py')],
    pathex=[],
    binaries=[],
    datas=[],
    hiddenimports=[],
    excludes=[
        'tkinter',
        'lib2to3',
        'pydoc_data',
        'xmlrpc',
        'unittest',
        'doctest',
        'difflib',
    ],
    noarchive=False,
)
pyz = PYZ(a.pure)
exe = EXE(
    pyz,
    a.scripts,
    [],
    exclude_binaries=True,
    name='word-engine',
    debug=False,
    console=True,
    disable_windowed_traceback=True,
)
coll = COLLECT(exe, a.binaries, a.datas, name='word-engine')
