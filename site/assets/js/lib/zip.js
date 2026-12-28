// Several zips' files in one zip, without unpacking them: each entry's compressed bytes are copied as they are
// under a new header, and a new directory goes at the end. The zips are scripts/family-zips.py's, so there are no
// Zip64 records, encryption or data descriptors to read. The format is PKWARE's APPNOTE.TXT.

const LOCAL = 0x04034b50;
const CENTRAL = 0x02014b50;
const END = 0x06054b50;
// A zip without Zip64 records can't pass 4 GB; no browser should be asked to hold that much anyway.
export const MOST_BYTES = 1e9;

// What's in a zip: each entry's name, its fields from the directory, and its compressed bytes.
export const entries = (buffer) => {
  const view = new DataView(buffer);
  let end = buffer.byteLength - 22;
  while (end >= 0 && view.getUint32(end, true) !== END) end--;
  if (end < 0) throw new Error("Not a zip");
  const found = [];
  let at = view.getUint32(end + 16, true);
  for (let i = view.getUint16(end + 10, true); i > 0; i--) {
    if (view.getUint32(at, true) !== CENTRAL) throw new Error("A damaged zip");
    const packed = view.getUint32(at + 20, true);
    const nameLength = view.getUint16(at + 28, true);
    const start = view.getUint32(at + 42, true);
    const data = start + 30 + view.getUint16(start + 26, true) + view.getUint16(start + 28, true);
    found.push({
      name: new TextDecoder().decode(new Uint8Array(buffer, at + 46, nameLength)),
      method: view.getUint16(at + 10, true),
      time: view.getUint32(at + 12, true),
      crc: view.getUint32(at + 16, true),
      packed,
      size: view.getUint32(at + 24, true),
      data: new Uint8Array(buffer, data, packed),
    });
    at += 46 + nameLength + view.getUint16(at + 30, true) + view.getUint16(at + 32, true);
  }
  return found;
};

const CRC = Uint32Array.from({ length: 256 }, (_, n) => {
  for (let i = 0; i < 8; i++) n = n & 1 ? 0xedb88320 ^ (n >>> 1) : n >>> 1;
  return n >>> 0;
});

// A new entry of plain text, stored as it is.
export const textEntry = (name, text, time) => {
  const data = new TextEncoder().encode(text);
  let crc = ~0;
  for (const byte of data) crc = CRC[(crc ^ byte) & 255] ^ (crc >>> 8);
  return { name, method: 0, time, crc: ~crc >>> 0, packed: data.length, size: data.length, data };
};

// One zip of the entries, as a Blob.
export const zip = (list) => {
  const parts = [];
  const directory = [];
  let offset = 0;
  for (const entry of list) {
    const name = new TextEncoder().encode(entry.name);
    // The fields the two headers share: version 2.0, a UTF-8 name, then how it's packed.
    const fields = new DataView(new ArrayBuffer(26));
    fields.setUint16(0, 20, true);
    fields.setUint16(2, 0x0800, true);
    fields.setUint16(4, entry.method, true);
    fields.setUint32(6, entry.time, true);
    fields.setUint32(10, entry.crc, true);
    fields.setUint32(14, entry.packed, true);
    fields.setUint32(18, entry.size, true);
    fields.setUint16(22, name.length, true);
    const local = new DataView(new ArrayBuffer(4));
    local.setUint32(0, LOCAL, true);
    parts.push(local, fields, name, entry.data);
    const before = new DataView(new ArrayBuffer(6));
    before.setUint32(0, CENTRAL, true);
    before.setUint16(4, 0x0314, true); // made by Unix, whose permissions follow
    const after = new DataView(new ArrayBuffer(14));
    after.setUint32(6, (0o100644 << 16) >>> 0, true);
    after.setUint32(10, offset, true);
    directory.push(before, fields, after, name);
    offset += 30 + name.length + entry.packed;
  }
  const length = directory.reduce((sum, part) => sum + part.byteLength, 0);
  const end = new DataView(new ArrayBuffer(22));
  end.setUint32(0, END, true);
  end.setUint16(8, list.length, true);
  end.setUint16(10, list.length, true);
  end.setUint32(12, length, true);
  end.setUint32(16, offset, true);
  return new Blob([...parts, ...directory, end], { type: "application/zip" });
};
