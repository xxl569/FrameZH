import pathlib, struct, hashlib, json

root = pathlib.Path('/tmp/frame-package')
dual_targets = [
    'Library/MobileSubstrate/DynamicLibraries/frame.dylib',
    'usr/local/bin/framecli',
]

def verify_macho_slice(d: bytes, label: str) -> dict:
    magic = struct.unpack_from('<I', d, 0)[0]
    assert magic == 0xfeedfacf, f'{label}: expected 64-bit Mach-O, got {hex(magic)}'
    cpu, sub = struct.unpack_from('<II', d, 4)
    assert cpu == 0x0100000c, f'{label}: unexpected cputype {hex(cpu)}'
    pos = 32
    sig = None
    ncmds = struct.unpack_from('<I', d, 16)[0]
    for _ in range(ncmds):
        cmd, sz = struct.unpack_from('<II', d, pos)
        if cmd == 0x1d:
            sig = struct.unpack_from('<II', d, pos + 8)
        pos += sz
    assert sig, f'{label}: missing LC_CODE_SIGNATURE'
    so, ss = sig
    smagic, length, count = struct.unpack_from('>III', d, so)
    assert smagic == 0xfade0cc0, f'{label}: bad SuperBlob magic {hex(smagic)}'
    checked = 0
    for j in range(count):
        slot, delta = struct.unpack_from('>II', d, so + 12 + j * 8)
        cd = so + delta
        if struct.unpack_from('>I', d, cd)[0] != 0xfade0c02:
            continue
        ho, ident, special, pages, limit = struct.unpack_from('>IIIII', d, cd + 16)
        hs, ht, platform, ps = struct.unpack_from('BBBB', d, cd + 36)
        assert ht in (1, 2, 3), f'{label}: unsupported hash type {ht}'
        for page in range(pages):
            raw = d[page * (1 << ps):min(limit, (page + 1) * (1 << ps))]
            digest = (hashlib.sha1(raw) if ht == 1 else hashlib.sha256(raw)).digest()[:hs]
            expected = d[cd + ho + page * hs:cd + ho + (page + 1) * hs]
            assert digest == expected, f'{label}: page hash mismatch sub={hex(sub)} page={page}'
        checked += pages
    assert checked > 0, f'{label}: no signed code pages verified'
    return {'cputype': hex(cpu), 'subtype': hex(sub), 'base_subtype': sub & 0xff, 'verified_page_hashes': checked}

results = []
for relative in dual_targets:
    p = root / relative
    assert p.is_file(), f'missing binary: {relative}'
    b = p.read_bytes()
    fat_magic = struct.unpack_from('>I', b, 0)[0]
    assert fat_magic == 0xcafebabe, f'{relative}: expected Universal Fat Mach-O, got {hex(fat_magic)}'
    nfat = struct.unpack_from('>I', b, 4)[0]
    assert nfat == 2, f'{relative}: expected 2 slices (arm64 + arm64e), got {nfat}'
    slices = []
    for i in range(nfat):
        fcpu, fsub, off, size, align = struct.unpack_from('>IIIII', b, 8 + i * 20)
        slices.append(verify_macho_slice(b[off:off + size], f'{relative}[{i}]'))
    base_subs = {s['base_subtype'] for s in slices}
    assert base_subs == {0, 2}, f'{relative}: expected arm64 (0) + arm64e (2), got {base_subs}'
    results.append({'file': relative, 'sha256': hashlib.sha256(b).hexdigest(), 'slices': slices})

# Verify FrameApp companion binary exists and is valid 64-bit arm64 Mach-O
app_bin = root / 'Applications/FrameApp.app/FrameApp'
assert app_bin.is_file(), 'missing Applications/FrameApp.app/FrameApp'
app_bytes = app_bin.read_bytes()
assert struct.unpack_from('<I', app_bytes, 0)[0] == 0xfeedfacf, 'FrameApp not 64-bit Mach-O'
assert (root / 'Library/MobileSubstrate/DynamicLibraries/frame.plist').is_file()
assert not (root / 'var/jb').exists(), 'unexpected /var/jb prefix inside roothide package'
print(json.dumps(results, indent=2))
