import { generateAgreementPair, generateSigningPair, verifyBytes, fromB64url, type Ed25519Pair } from '../src/remote/crypto.js';
import { encodeEnvelope, newId, type Envelope, type ResultPayload } from '../src/remote/protocol.js';

/** Điện thoại giả: làm đúng những gì app PetServe Z sẽ làm phía điện thoại. */
export class FakePhone {
  readonly sign: Ed25519Pair = generateSigningPair();
  readonly agree: Ed25519Pair = generateAgreementPair();
  constructor(
    readonly deviceId = `phone-${newId()}`,
    readonly name = 'Điện thoại thử',
    private readonly now: () => number = Date.now,
  ) {}

  pairEnvelope(token: string, overrides: Record<string, unknown> = {}): Envelope {
    return encodeEnvelope(this.sign, {
      v: 1,
      kind: 'pair',
      token,
      deviceId: this.deviceId,
      name: this.name,
      signKey: this.sign.publicKey,
      issuedAt: this.now(),
      ...overrides,
    });
  }

  command(action: string, overrides: Record<string, unknown> = {}, signer: Ed25519Pair = this.sign): Envelope {
    return encodeEnvelope(signer, {
      v: 1,
      kind: 'command',
      id: newId(),
      deviceId: this.deviceId,
      issuedAt: this.now(),
      action,
      ...overrides,
    });
  }
}

/** Đọc câu trả lời và kiểm tra chữ ký của Z Desk. */
export function readReply(body: Envelope, deskKey: string): ResultPayload {
  const bytes = fromB64url(body.payload);
  if (!verifyBytes(deskKey, bytes, body.sig)) throw new Error('chữ ký Z Desk không khớp');
  return JSON.parse(bytes.toString('utf8')) as ResultPayload;
}
