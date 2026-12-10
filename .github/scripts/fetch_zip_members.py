"""Fetch only named members from a remote zip with HTTP range requests (the 1.3 GB export-template archive
holds the 10 MB web templates we need). usage: fetch_zip_members.py <url> <member suffix>..."""
import struct, sys, time, zlib, urllib.request
url, names = sys.argv[1], sys.argv[2:]
def rng(a, b):
    # Three tries: a flaky network on the runner should not fail the build (Gemini note on #27).
    for attempt in range(3):
        try:
            req = urllib.request.Request(url, headers={"Range": f"bytes={a}-{b}"})
            with urllib.request.urlopen(req, timeout=300) as r:
                data = r.read()
            if len(data) == b - a + 1:
                return data
        except OSError:
            if attempt == 2:
                raise
        time.sleep(3)
    raise OSError(f"short read for bytes {a}-{b}")
head = urllib.request.urlopen(urllib.request.Request(url, method="HEAD"), timeout=60)
size = int(head.headers["Content-Length"])
tail = rng(size - 70000, size - 1)
i = tail.rfind(b"PK\x05\x06")
cd_size, cd_off = struct.unpack("<II", tail[i+12:i+20])
if cd_off == 0xFFFFFFFF:  # zip64
    j = tail.rfind(b"PK\x06\x06")
    cd_size, cd_off = struct.unpack("<QQ", tail[j+40:j+56])
cd = rng(cd_off, cd_off + cd_size - 1)
p = 0
while p < len(cd) and cd[p:p+4] == b"PK\x01\x02":
    method, = struct.unpack("<H", cd[p+10:p+12])
    csize, usize, nlen, elen, clen = struct.unpack("<IIHHH", cd[p+20:p+34])
    loff, = struct.unpack("<I", cd[p+42:p+46])
    name = cd[p+46:p+46+nlen].decode()
    extra = cd[p+46+nlen:p+46+nlen+elen]
    if 0xFFFFFFFF in (csize, usize, loff):
        k = 0
        while k < len(extra):
            hid, hl = struct.unpack("<HH", extra[k:k+4]); body = extra[k+4:k+4+hl]; q = 0
            if hid == 1:
                if usize == 0xFFFFFFFF: usize, = struct.unpack("<Q", body[q:q+8]); q += 8
                if csize == 0xFFFFFFFF: csize, = struct.unpack("<Q", body[q:q+8]); q += 8
                if loff == 0xFFFFFFFF: loff, = struct.unpack("<Q", body[q:q+8]); q += 8
            k += 4 + hl
    if any(name.endswith(n) for n in names):
        lh = rng(loff, loff + 29)
        ln, le = struct.unpack("<HH", lh[26:30])
        data = rng(loff + 30 + ln + le, loff + 30 + ln + le + csize - 1)
        out = zlib.decompress(data, -15) if method == 8 else data
        open(name.split("/")[-1], "wb").write(out)
        print("got", name, len(out))
    p += 46 + nlen + elen + clen
