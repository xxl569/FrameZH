import pathlib, struct, hashlib, json

root = pathlib.Path('/tmp/frame-package')
dual_targets = [
    'Library/MobileSubstrate/DynamicLibraries/frame.dylib',
    'Library/MobileSubstrate/DynamicLibraries/FrameAppZH.dylib',
    'usr/local/bin/framecli',
]

def inspect_chained_ptr_formats(d: bytes, off: int) -> list:
    fver, starts_off = struct.unpack_from('<II', d, off)
    seg_cnt = struct.unpack_from('<I', d, off + starts_off)[0]
    fmts = []
    for si in range(seg_cnt):
        s_off = struct.unpack_from('<I', d, off + starts_off + 4 + si * 4)[0]
        if s_off == 0:
            continue
        p = off + starts_off + s_off
        _, _, ptr_fmt = struct.unpack_from('<IHH', d, p)
        fmts.append(ptr_fmt)
    return fmts

def verify_macho_slice(d: bytes, label: str, fat_sub: int) -> dict:
    magic = struct.unpack_from('<I', d, 0)[0]
    assert magic == 0xfeedfacf, f'{label}: expected 64-bit Mach-O, got {hex(magic)}'
    cpu, sub = struct.unpack_from('<II', d, 4)
    assert cpu == 0x0100000c, f'{label}: unexpected cputype {hex(cpu)}'
    assert sub == fat_sub, f'{label}: fat subtype {hex(fat_sub)} != macho subtype {hex(sub)}'
    pos = 32
    sig = None
    chained = None
    ncmds = struct.unpack_from('<I', d, 16)[0]
    for _ in range(ncmds):
        cmd, sz = struct.unpack_from('<II', d, pos)
        if cmd == 0x1d:
            sig = struct.unpack_from('<II', d, pos + 8)
        elif cmd == 0x80000034:
            chained = struct.unpack_from('<II', d, pos + 8)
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

    ptr_fmts = inspect_chained_ptr_formats(d, chained[0]) if chained else []
    base_sub = sub & 0xff
    if base_sub == 2:
        assert sub == 0x80000002, f'{label}: arm64e must use New ABI (0x80000002), got {hex(sub)}'
        assert chained is not None, f'{label}: arm64e missing LC_DYLD_CHAINED_FIXUPS'
        assert ptr_fmts and all(f == 12 for f in ptr_fmts), (
            f'{label}: arm64e must use DYLD_CHAINED_PTR_ARM64E_USERLAND24 (12), got {ptr_fmts}'
        )
    return {
        'cputype': hex(cpu),
        'subtype': hex(sub),
        'base_subtype': base_sub,
        'chained_ptr_formats': ptr_fmts,
        'verified_page_hashes': checked,
    }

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
        slices.append(verify_macho_slice(b[off:off + size], f'{relative}[{i}]', fsub))
    subs = {s['subtype'] for s in slices}
    assert subs == {'0x0', '0x80000002'}, f'{relative}: expected arm64 (0x0) + arm64e New ABI (0x80000002), got {subs}'
    results.append({'file': relative, 'sha256': hashlib.sha256(b).hexdigest(), 'slices': slices})

# Verify FrameApp companion binary and embedded Frameworks exist, are executable, and pass page-hash verification
companion_bins = [
    'Applications/FrameApp.app/FrameApp',
    'Applications/FrameApp.app/Frameworks/Tetra.framework/Tetra',
    'Applications/FrameApp.app/Frameworks/XKAPI.framework/XKAPI',
    'Applications/FrameApp.app/Frameworks/libswift_Concurrency.dylib',
]
for rel in companion_bins:
    fp = root / rel
    assert fp.is_file(), f'missing companion binary: {rel}'
    mode = fp.stat().st_mode
    assert (mode & 0o111) != 0, f'companion binary not executable ({oct(mode)}): {rel}'
    info = verify_macho_slice(fp.read_bytes(), rel, 0x0)
    results.append({'file': rel, 'mode': oct(mode & 0o777), 'slice': info})

assert (root / 'Library/MobileSubstrate/DynamicLibraries/frame.plist').is_file()
assert (root / 'Library/MobileSubstrate/DynamicLibraries/FrameAppZH.plist').is_file()
assert (root / 'Applications/FrameApp.app/zh-Hans.lproj/Localizable.strings').is_file()
assert not (root / 'var/jb').exists(), 'unexpected /var/jb prefix inside roothide package'
print(json.dumps(results, indent=2))
