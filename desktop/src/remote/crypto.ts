import {
  createCipheriv,
  createDecipheriv,
  createPrivateKey,
  createPublicKey,
  diffieHellman,
  generateKeyPairSync,
  hkdfSync,
  randomBytes,
  sign,
  verify,
  type KeyObject,
} from 'node:crypto';

/**
 * Mã hóa cho R1, chọn loại mà Dart (gói cryptography) cũng làm được:
 * - Ed25519 để ký lệnh và câu trả lời.
 * - X25519 + HKDF-SHA256 + AES-256-GCM để gói ID và mật khẩu chỉ điện thoại mở được.
 * Khóa công khai trao đổi dạng 32 byte thô, mã base64url không đệm.
 */

export const SEAL_INFO = 'petserve-r1-seal-v1';

export interface Ed25519Pair {
  publicKey: string;
  privateKey: string;
}

export function b64url(bytes: Uint8Array): string {
  return Buffer.from(bytes).toString('base64url');
}

export function fromB64url(text: string): Buffer {
  if (!/^[A-Za-z0-9_-]*$/.test(text)) throw new Error('không phải base64url');
  return Buffer.from(text, 'base64url');
}

export function generateSigningPair(): Ed25519Pair {
  const { publicKey, privateKey } = generateKeyPairSync('ed25519');
  return { publicKey: rawPublic(publicKey), privateKey: rawPrivate(privateKey) };
}

export function generateAgreementPair(): Ed25519Pair {
  const { publicKey, privateKey } = generateKeyPairSync('x25519');
  return { publicKey: rawPublic(publicKey), privateKey: rawPrivate(privateKey) };
}

function rawPublic(key: KeyObject): string {
  const jwk = key.export({ format: 'jwk' });
  return jwk.x!;
}

function rawPrivate(key: KeyObject): string {
  const jwk = key.export({ format: 'jwk' });
  return jwk.d!;
}

function publicKeyObject(crv: 'Ed25519' | 'X25519', raw: string): KeyObject {
  if (fromB64url(raw).length !== 32) throw new Error('khóa công khai phải dài 32 byte');
  return createPublicKey({ key: { kty: 'OKP', crv, x: raw }, format: 'jwk' });
}

function privateKeyObject(crv: 'Ed25519' | 'X25519', pair: Ed25519Pair): KeyObject {
  return createPrivateKey({ key: { kty: 'OKP', crv, x: pair.publicKey, d: pair.privateKey }, format: 'jwk' });
}

export function signBytes(pair: Ed25519Pair, data: Uint8Array): string {
  return b64url(sign(null, data, privateKeyObject('Ed25519', pair)));
}

/** Trả về false thay vì ném lỗi khi khóa, chữ ký hoặc dữ liệu hỏng. */
export function verifyBytes(publicKey: string, data: Uint8Array, signature: string): boolean {
  try {
    const sig = fromB64url(signature);
    if (sig.length !== 64) return false;
    return verify(null, data, publicKeyObject('Ed25519', publicKey), sig);
  } catch {
    return false;
  }
}

export interface Sealed {
  /** Khóa X25519 dùng một lần của Z Desk. */
  epk: string;
  nonce: string;
  /** Bản mã kèm thẻ GCM 16 byte ở cuối. */
  ct: string;
}

function sealKey(shared: Buffer, epk: string, rpk: string): Buffer {
  const salt = Buffer.concat([fromB64url(epk), fromB64url(rpk)]);
  return Buffer.from(hkdfSync('sha256', shared, salt, SEAL_INFO, 32));
}

/** Gói dữ liệu chỉ người giữ khóa riêng X25519 ứng với `recipientPublicKey` mở được. */
export function seal(recipientPublicKey: string, plaintext: Uint8Array): Sealed {
  const recipient = publicKeyObject('X25519', recipientPublicKey);
  const { publicKey, privateKey } = generateKeyPairSync('x25519');
  const epk = rawPublic(publicKey);
  const key = sealKey(diffieHellman({ privateKey, publicKey: recipient }), epk, recipientPublicKey);
  const nonce = randomBytes(12);
  const cipher = createCipheriv('aes-256-gcm', key, nonce);
  const ct = Buffer.concat([cipher.update(plaintext), cipher.final(), cipher.getAuthTag()]);
  key.fill(0);
  return { epk, nonce: b64url(nonce), ct: b64url(ct) };
}

/** Mặt mở gói, dùng trong test và làm mẫu cho phía điện thoại. */
export function open(recipient: Ed25519Pair, sealed: Sealed): Buffer {
  const key = sealKey(
    diffieHellman({ privateKey: privateKeyObject('X25519', recipient), publicKey: publicKeyObject('X25519', sealed.epk) }),
    sealed.epk,
    recipient.publicKey,
  );
  const body = fromB64url(sealed.ct);
  if (body.length < 16) throw new Error('bản mã quá ngắn');
  const decipher = createDecipheriv('aes-256-gcm', key, fromB64url(sealed.nonce));
  decipher.setAuthTag(body.subarray(body.length - 16));
  return Buffer.concat([decipher.update(body.subarray(0, body.length - 16)), decipher.final()]);
}
