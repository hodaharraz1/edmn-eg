/**
 * The iOS app's generated client (swift-openapi-runtime) writes a file part's header as
 * `content-disposition: form-data; filename="x.jpg"; name="front"`. RFC 7578 does not order the parameters, but the
 * runtime's `Request.formData()` parser rejects a part whose `filename` comes before `name`, so every upload from the
 * iOS app (identity photos, payment receipts, dispute evidence, attachments, seller documents) failed with
 * `invalid_multipart`.
 *
 * This puts `name` first in each part's content-disposition. Only the header block of each part (from its boundary line
 * to the first blank line) is touched; part bodies, including binary file bytes, are copied unchanged.
 */
export function nameFirstDispositions(raw: Buffer, boundary: string): Buffer {
  const delimiter = Buffer.from(`--${boundary}`, 'latin1');
  const blank = Buffer.from('\r\n\r\n', 'latin1');
  const out: Buffer[] = [];
  let at = raw.indexOf(delimiter);
  if (at < 0) return raw;
  out.push(raw.subarray(0, at));
  while (at >= 0) {
    const headersStart = at + delimiter.length;
    const headersEnd = raw.indexOf(blank, headersStart);
    if (headersEnd < 0) {
      // The closing delimiter (`--boundary--`) or a truncated body: nothing left to rewrite.
      out.push(raw.subarray(at));
      break;
    }
    const nextDelimiter = raw.indexOf(delimiter, headersStart);
    if (nextDelimiter >= 0 && nextDelimiter < headersEnd) {
      // An empty part or the closing delimiter comes first: copy up to the next delimiter as is.
      out.push(raw.subarray(at, nextDelimiter));
      at = nextDelimiter;
      continue;
    }
    out.push(delimiter);
    out.push(Buffer.from(reorder(raw.subarray(headersStart, headersEnd).toString('latin1')), 'latin1'));
    const bodyEnd = raw.indexOf(delimiter, headersEnd);
    out.push(raw.subarray(headersEnd, bodyEnd < 0 ? raw.length : bodyEnd));
    at = bodyEnd;
  }
  return Buffer.concat(out);
}

/** Splits a header value on `;` outside quoted strings. */
function splitParams(value: string): string[] {
  const parts: string[] = [];
  let current = '';
  let quoted = false;
  for (let k = 0; k < value.length; k++) {
    const ch = value[k];
    if (quoted && ch === '\\' && k + 1 < value.length) {
      current += ch + value[++k];
      continue;
    }
    if (ch === '"') quoted = !quoted;
    if (ch === ';' && !quoted) {
      parts.push(current.trim());
      current = '';
      continue;
    }
    current += ch;
  }
  parts.push(current.trim());
  return parts;
}

function reorder(headers: string): string {
  return headers.replace(/^(content-disposition:[ \t]*)([^\r\n]*)/im, (line, head: string, value: string) => {
    const [type, ...params] = splitParams(value);
    const key = (p: string) => p.slice(0, p.indexOf('=')).trim().toLowerCase();
    const nameAt = params.findIndex((p) => key(p) === 'name');
    const filenameAt = params.findIndex((p) => key(p) === 'filename' || key(p) === 'filename*');
    if (nameAt < 0 || filenameAt < 0 || nameAt < filenameAt) return line;
    const [name] = params.splice(nameAt, 1);
    return `${head}${[type, name, ...params].join('; ')}`;
  });
}

/** The boundary parameter of a multipart content type, or null. */
export function boundaryOf(contentType: string): string | null {
  const m = /;\s*boundary=(?:"([^"]+)"|([^;\s]+))/i.exec(contentType);
  return m ? (m[1] ?? m[2]) : null;
}
