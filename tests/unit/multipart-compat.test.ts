import { describe, expect, it } from 'vitest';
import { boundaryOf, nameFirstDispositions } from '@/server/api/multipart-compat';

/**
 * The body below is byte for byte what the iOS app's generated client (swift-openapi-runtime) sends: the boundary
 * prefix, lower-case sorted part headers, `filename` before `name`, and the closing `--` followed by two CRLFs.
 */
const BOUNDARY = '__X_SWIFT_OPENAPI_12345678901234567890';

function swiftBody(file: Buffer): Buffer {
  const part = (headers: string[], body: Buffer | string) =>
    Buffer.concat([Buffer.from(`\r\n${headers.map((h) => `${h}\r\n`).join('')}\r\n`), Buffer.isBuffer(body) ? body : Buffer.from(body), Buffer.from(`\r\n--${BOUNDARY}`)]);
  return Buffer.concat([
    Buffer.from(`--${BOUNDARY}`),
    part(['content-disposition: form-data; name="legalName"', 'content-type: text/plain'], 'اختبار الشاشات تجربة'),
    part(['content-disposition: form-data; name="nationalId"', 'content-type: text/plain'], '29001011234567'),
    part(['content-disposition: form-data; filename="بطاقة.jpg"; name="front"', 'content-type: application/octet-stream'], file),
    Buffer.from('--\r\n\r\n'),
  ]);
}

const parse = (body: Buffer) =>
  new Response(new Uint8Array(body), { headers: { 'content-type': `multipart/form-data; boundary=${BOUNDARY}` } }).formData();

describe('multipart from the iOS client', () => {
  it('is rejected by the platform parser as sent, which is why every iOS upload failed', async () => {
    await expect(parse(swiftBody(Buffer.alloc(64, 1)))).rejects.toThrow();
  });

  it('is read with every field and the exact file bytes once name comes first', async () => {
    // File bytes that themselves contain a disposition-like header must come through untouched.
    const file = Buffer.concat([Buffer.from([0xff, 0xd8, 0x00, 0x0d, 0x0a]), Buffer.from('\r\n\r\ncontent-disposition: form-data; filename="a"; name="b"\r\n'), Buffer.alloc(300, 0xab)]);
    const form = await parse(nameFirstDispositions(swiftBody(file), BOUNDARY));
    expect(form.get('legalName')).toBe('اختبار الشاشات تجربة');
    expect(form.get('nationalId')).toBe('29001011234567');
    const front = form.get('front') as File;
    expect(Buffer.from(await front.arrayBuffer()).equals(file)).toBe(true);
    expect(front.name).toBe('بطاقة.jpg');
  });

  it('leaves a body that already has name first byte for byte the same', () => {
    const body = Buffer.from(`--${BOUNDARY}\r\ncontent-disposition: form-data; name="front"; filename="a.jpg"\r\n\r\nxyz\r\n--${BOUNDARY}--\r\n`);
    expect(nameFirstDispositions(body, BOUNDARY).equals(body)).toBe(true);
  });

  it('reads the boundary, quoted or not', () => {
    expect(boundaryOf(`multipart/form-data; boundary=${BOUNDARY}`)).toBe(BOUNDARY);
    expect(boundaryOf('multipart/form-data; boundary="a b"')).toBe('a b');
    expect(boundaryOf('multipart/form-data')).toBeNull();
  });
});
