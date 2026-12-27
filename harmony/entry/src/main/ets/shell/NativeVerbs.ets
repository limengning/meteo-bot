import { common, Want } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { J } from '../core/Json';
import {
  BRIDGE_DIRECT_PAIRINGS_VERB,
  BRIDGE_SHARED_AGENTS_VERB,
  BRIDGE_SPEECH_VERB,
  BRIDGE_STORE_VERB
} from './BridgeNative';

export type NativeStorageReader = (key: string) => string | null;
export type NativeInstallationsReader = () => string[];

function result1(key: string, value: J): J {
  const map = new Map<string, J>();
  map.set(key, value);
  return J.vObj(map);
}

function result2(key1: string, value1: J, key2: string, value2: J): J {
  const map = new Map<string, J>();
  map.set(key1, value1);
  map.set(key2, value2);
  return J.vObj(map);
}

function result3(key1: string, value1: J, key2: string, value2: J, key3: string, value3: J): J {
  const map = new Map<string, J>();
  map.set(key1, value1);
  map.set(key2, value2);
  map.set(key3, value3);
  return J.vObj(map);
}

function result4(key1: string, value1: J, key2: string, value2: J, key3: string, value3: J,
  key4: string, value4: J): J {
  const map = new Map<string, J>();
  map.set(key1, value1);
  map.set(key2, value2);
  map.set(key3, value3);
  map.set(key4, value4);
  return J.vObj(map);
}

export class HarmonyNativeVerbs {
  private readonly context: common.UIAbilityContext | null;
  private readonly readStorage: NativeStorageReader;
  private readonly readInstallations: NativeInstallationsReader;

  constructor(context: common.UIAbilityContext | null, readStorage: NativeStorageReader,
    readInstallations: NativeInstallationsReader) {
    this.context = context;
    this.readStorage = readStorage;
    this.readInstallations = readInstallations;
  }

  async serve(verb: string, params: J): Promise<J> {
    if (verb === 'native.clipboard.write') {
      return this.clipboardWrite(params.str('value') ?? '');
    }
    if (verb === 'native.clipboard.read') {
      return this.clipboardRead();
    }
    if (verb === 'native.audio.start') {
      const sampleRate = params.int('sampleRate') ?? 16_000;
      return result3('started', J.vBool(false), 'sampleRate', J.vNum(sampleRate),
        'permission', J.vStr('undetermined'));
    }
    if (verb === 'native.audio.read') {
      return result4('base64', J.vStr(''), 'droppedBytes', J.vNum(0), 'recording', J.vBool(false),
        'interruption', J.vNull());
    }
    if (verb === 'native.audio.stop') {
      return result3('stopped', J.vBool(false), 'base64', J.vStr(''), 'droppedBytes', J.vNum(0));
    }
    if (verb === 'native.storage.read') {
      const value = this.readStorage(params.str('key') ?? '');
      return result1('value', value === null ? J.vNull() : J.vStr(value));
    }
    if (verb === 'native.a11y.announce') {
      return result1('announced', J.vBool(false));
    }
    if (verb === 'native.link.open') {
      return this.openLink(params.str('url') ?? '');
    }
    if (verb === BRIDGE_SHARED_AGENTS_VERB) {
      return result1('sent', J.vBool(false));
    }
    if (verb === BRIDGE_DIRECT_PAIRINGS_VERB) {
      const ids: J[] = [];
      let count = 0;
      for (const id of this.readInstallations()) {
        if (count >= 256) {
          break;
        }
        if (id.length >= 1 && id.length <= 256) {
          ids.push(J.vStr(id));
          count++;
        }
      }
      return result1('installationIds', J.vArr(ids));
    }
    if (verb === BRIDGE_SPEECH_VERB) {
      return this.speech(params.str('action') ?? '');
    }
    if (verb === BRIDGE_STORE_VERB) {
      if (params.str('action') === 'write') {
        return result2('written', J.vBool(false), 'refusal', J.vStr('unavailable'));
      }
      return result1('refusal', J.vStr('unavailable'));
    }
    throw new Error(verb + ' is not implemented on this build');
  }

  private async clipboardWrite(value: string): Promise<J> {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, value);
      await pasteboard.getSystemPasteboard().setData(data);
      return result1('written', J.vBool(true));
    } catch (e) {
      return result1('written', J.vBool(false));
    }
  }

  private async clipboardRead(): Promise<J> {
    try {
      const data = await pasteboard.getSystemPasteboard().getData();
      const text = data.getPrimaryText();
      return result1('value', J.vStr(text));
    } catch (e) {
      return result1('value', J.vStr(''));
    }
  }

  private async openLink(url: string): Promise<J> {
    const ability = this.context;
    if (ability === null) {
      return result1('opened', J.vBool(false));
    }
    try {
      const want: Want = { action: 'ohos.want.action.viewData', uri: url };
      await ability.startAbility(want);
      return result1('opened', J.vBool(true));
    } catch (e) {
      return result1('opened', J.vBool(false));
    }
  }

  private speech(action: string): J {
    if (action === 'status') {
      return result3('status', J.vStr('unsupported'), 'locale', J.vNull(),
        'preference', J.vStr('computer'));
    }
    if (action === 'start') {
      return result3('started', J.vBool(false), 'locale', J.vNull(), 'reason', J.vStr('unsupported'));
    }
    if (action === 'read') {
      return result4('revision', J.vNum(0), 'committed', J.vStr(''), 'tentative', J.vStr(''),
        'failure', J.vStr('unsupported'));
    }
    if (action === 'finish') {
      return result2('text', J.vNull(), 'failure', J.vStr('unsupported'));
    }
    return J.vObj(new Map<string, J>());
  }
}
