// Build a valid MotoCare DOCX template for the docx_template package.
//
// ROOT CAUSE FIX: docx_template's SdtView.parse() (third_party/docx_template/
// lib/src/std_view.dart) only recognises a content control when <w:sdtPr>
// contains <w:tag>, <w:alias> AND <w:id>. Without <w:id> it returns null,
// so tags were never registered and the raw tag text leaked into output
// (TagPolicy.removeAll removed nothing). This script regenerates
// assets/report_template.docx with <w:id> on every SDT.
//
// Tags must match the Content keys in lib/features/reports/word_service.dart:
//   text  : docname, passport, tablelist, plainview
//   table : table  (cells key1..key4, header row + 1 data row template)
//
// Run: node tools/build_word_template.js
const fs = require('fs');
const path = require('path');

function crcTable() {
  const t = new Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) {
      c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    }
    t[n] = c >>> 0;
  }
  return t;
}
const CRC = crcTable();
function crc32(buf) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) {
    c = CRC[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  }
  return (c ^ 0xffffffff) >>> 0;
}

// Minimal ZIP "store" (no compression) writer. DOCX/XML compresses fine
// but "store" keeps this script dependency-free; Word/Excel/libdocx read it.
function storeZip(files) {
  const enc = [];
  const central = [];
  let offset = 0;
  for (const f of files) {
    const data = Buffer.isBuffer(f.data) ? f.data : Buffer.from(f.data, 'utf8');
    const nameB = Buffer.from(f.name, 'utf8');
    const crc = crc32(data);

    const local = Buffer.alloc(30 + nameB.length);
    local.writeUInt32LE(0x04034b50, 0);
    local.writeUInt16LE(20, 4); // version needed
    local.writeUInt16LE(0x0800, 6); // UTF-8 names
    local.writeUInt16LE(0, 8); // store
    local.writeUInt32LE(crc, 14);
    local.writeUInt32LE(data.length, 18);
    local.writeUInt32LE(data.length, 22);
    local.writeUInt16LE(nameB.length, 26);
    local.writeUInt16LE(0, 28);
    nameB.copy(local, 30);
    enc.push(local, data);

    const cdir = Buffer.alloc(46 + nameB.length);
    cdir.writeUInt32LE(0x02014b50, 0);
    cdir.writeUInt16LE(20, 4);
    cdir.writeUInt16LE(20, 6);
    cdir.writeUInt16LE(0x0800, 8);
    cdir.writeUInt16LE(0, 10);
    cdir.writeUInt16LE(0, 12);
    cdir.writeUInt16LE(0, 14);
    cdir.writeUInt32LE(crc, 16);
    cdir.writeUInt32LE(data.length, 20);
    cdir.writeUInt32LE(data.length, 24);
    cdir.writeUInt16LE(nameB.length, 28);
    cdir.writeUInt16LE(0, 30);
    cdir.writeUInt16LE(0, 32);
    cdir.writeUInt16LE(0, 34);
    cdir.writeUInt16LE(0, 36);
    cdir.writeUInt32LE(0, 38); // crc -> unused in central
    cdir.writeUInt32LE(offset, 42);
    nameB.copy(cdir, 46);
    central.push(cdir);
    offset += local.length + data.length;
  }
  const localBlob = Buffer.concat(enc);
  const centralBlob = Buffer.concat(central);
  const eocd = Buffer.alloc(22);
  eocd.writeUInt32LE(0x06054b50, 0);
  eocd.writeUInt16LE(0, 4);
  eocd.writeUInt16LE(0, 6);
  eocd.writeUInt16LE(files.length, 8);
  eocd.writeUInt16LE(files.length, 10);
  eocd.writeUInt32LE(centralBlob.length, 12);
  eocd.writeUInt32LE(localBlob.length, 16);
  eocd.writeUInt16LE(0, 20);
  return Buffer.concat([localBlob, centralBlob, eocd]);
}

const W = 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"';
const R = 'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"';
const NS = 'http://schemas.openxmlformats.org/package/2006/relationships';

function esc(t) {
  return String(t)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;');
}

function sdt({ id, tag, title, inner }) {
  return `<w:sdt><w:sdtPr><w:id w:val="${id}"/><w:tag w:val="${tag}"/><w:alias w:val="${title}"/></w:sdtPr><w:sdtContent>${inner}</w:sdtContent></w:sdt>`;
}

function run(text, { bold = false, size = 22, color = '', align = '' } = {}) {
  const pPr = `<w:pPr>${align ? `<w:jc w:val="${align}"/>` : ''}</w:pPr>`;
  const rPr = [
    bold ? '<w:b/>' : '',
    color ? `<w:color w:val="${color}"/>` : '',
    `<w:sz w:val="${size}"/><w:szCs w:val="${size}"/>`,
  ].join('');
  return `<w:p>${pPr}<w:r><w:rPr>${rPr}</w:rPr><w:t xml:space="preserve">${esc(text)}</w:t></w:r></w:p>`;
}

function sdtText(id, tag, title, text, opts = {}) {
  return sdt({
    id,
    tag,
    title,
    inner: run(text, opts),
  });
}

function table(id) {
  // One template row is enough: docx_template duplicates RowView per row.
  // Header row is static; the single data row holds key1..key4 tags.
  const tcPr = '<w:tcPr><w:tcW w:w="0" w:type="auto"/></w:tcPr>';
  const headerCells = ['No', 'Tanggal', 'Jenis Servis', 'Odometer', 'Biaya (Rp)'];
  const headerRow = `<w:tr>${headerCells
    .map(
      (c) =>
        `<w:tc>${tcPr}<w:tcPr><w:tcW w:w="0" w:type="auto"/><w:shd w:val="clear" w:fill="1E3A8A"/></w:tcPr>${run(c, {
          bold: true,
          size: 20,
          color: 'FFFFFF',
        })}</w:tc>`,
    )
    .join('')}</w:tr>`;

  // Key cells must be plain-text SDT (tag "table" = row view; cells are text
  // tags key1..key4). The library's RowView expects child SDTs named by the
  // TextContent keys passed in word_service.dart.
  const keyDefs = ['Tanggal', 'Jenis Servis', 'Odometer', 'Biaya'];
  const dataCells = keyDefs
    .map((c, i) => {
      const k = `key${i + 1}`;
      return `<w:tc><w:tcPr><w:tcW w:w="0" w:type="auto"/></w:tcPr>${sdt({
        id: 3100 + i,
        tag: 'text',
        title: k,
        inner: run(c, { size: 20 }),
      })}</w:tc>`;
    })
    .join('');

  const dataRow = `<w:tr>${dataCells}</w:tr>`;

  return `<w:sdt><w:sdtPr><w:id w:val="${id}"/><w:tag w:val="table"/><w:alias w:val="table"/></w:sdtPr><w:sdtContent><w:tbl><w:tblPr><w:tblW w:w="5000" w:type="pct"/><w:tblBorders><w:top w:val="single" w:sz="4" w:color="1E3A8A"/><w:left w:val="single" w:sz="4" w:color="1E3A8A"/><w:bottom w:val="single" w:sz="4" w:color="1E3A8A"/><w:right w:val="single" w:sz="4" w:color="1E3A8A"/><w:insideH w:val="single" w:sz="4" w:color="1E3A8A"/><w:insideV w:val="single" w:sz="4" w:color="1E3A8A"/></w:tblBorders></w:tblPr>${headerRow}${dataRow}</w:tbl></w:sdtContent></w:sdt>`;
}

const body = [
  run('MOTOCARE', { bold: true, size: 40, color: '1E3A8A', align: 'center' }),
  run('Laporan Perawatan & Manajemen Bengkel', { bold: true, size: 24, color: '1E3A8A', align: 'center' }),
  sdtText(201, 'text', 'docname', 'Laporan Riwayat Servis', { bold: true, size: 28, align: 'center' }),
  run('Periode & Identitas', { bold: true, size: 22, color: '1E3A8A' }),
  sdtText(202, 'text', 'passport', 'Pemilik: | Kendaraan: | No. Polisi: | Periode: ', { size: 22 }),
  run('Ringkasan Laporan', { bold: true, size: 22, color: '1E3A8A' }),
  sdtText(203, 'text', 'plainview', 'Ringkasan data akan ditampilkan di sini.', { size: 22 }),
  run('Detail Riwayat Servis', { bold: true, size: 22, color: '1E3A8A' }),
  table(301),
  run('Catatan', { bold: true, size: 22, color: '1E3A8A' }),
  sdtText(204, 'text', 'tablelist', 'Tidak ada catatan.', { size: 22 }),
  run('Laporan ini dihasilkan oleh aplikasi MotoCare.', { size: 18, color: '64748B' }),
].join('\n');

const document = `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document ${W} ${R}>
<w:body>
${body}
  <w:sectPr>
    <w:pgSz w:w="12240" w:h="15840"/>
    <w:pgMar w:top="1080" w:right="1080" w:bottom="1080" w:left="1080" w:header="720" w:footer="720" w:gutter="0"/>
  </w:sectPr>
</w:body>
</w:document>`;

const contentTypes = `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
<Default Extension="xml" ContentType="application/xml"/>
<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
</Types>`;

const rels = `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="${NS}">
<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
</Relationships>`;

const buf = storeZip([
  { name: '[Content_Types].xml', data: contentTypes },
  { name: '_rels/.rels', data: rels },
  { name: 'word/document.xml', data: document },
]);

const outPath = path.join(__dirname, '..', 'assets', 'report_template.docx');
fs.writeFileSync(outPath, buf);
console.log('Wrote', outPath, buf.length, 'bytes');
console.log('SDT ids present:', (document.match(/<w:id w:val="/g) || []).length);
console.log('Raw placeholder text remains:', /<w:t[^>]*>(docname|passport|tablelist|plainview|key1)<\/w:t>/.test(document));
