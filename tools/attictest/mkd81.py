import sys
def make_d81(files, out, name=b"ATTIC TEST", did=b"MS"):
    img = bytearray(80*40*256)
    def off(t, s): return ((t-1)*40 + s)*256
    used = set()
    # header
    h = off(40,0)
    img[h:h+2] = bytes([40,3]); img[h+2] = 0x44
    img[h+4:h+20] = name.ljust(16, b'\xa0'); img[h+20:h+22] = b'\xa0\xa0'
    img[h+22:h+24] = did; img[h+24] = 0xa0; img[h+25:h+27] = b'3D'; img[h+27:h+29] = b'\xa0\xa0'
    for s in range(4): used.add((40,s))
    # files on tracks 1.. sequentially
    t, s = 1, 0
    dirents = []
    for fname, data in files:
        chunks = [data[i:i+254] for i in range(0, len(data), 254)] or [b'']
        first = (t, s); secs = []
        for c in chunks:
            secs.append((t, s)); used.add((t, s))
            s += 1
            if s == 40: t, s = t+1, 0
            if t == 40: t = 41
        for i, (tt, ss) in enumerate(secs):
            o = off(tt, ss); c = chunks[i]
            if i+1 < len(secs): img[o:o+2] = bytes(secs[i+1])
            else: img[o] = 0; img[o+1] = len(c)+1
            img[o+2:o+2+len(c)] = c
        dirents.append((fname, first, len(secs)))
    d = off(40,3)
    img[d+1] = 0xff
    for i, (fname, first, n) in enumerate(dirents):
        e = d + i*32
        img[e+2] = 0x82; img[e+3:e+5] = bytes(first)
        img[e+5:e+21] = fname.ljust(16, b'\xa0'); img[e+30] = n & 255; img[e+31] = n >> 8
    # BAM
    for half, sec in ((0,1),(1,2)):
        b = off(40, sec)
        img[b:b+2] = bytes([40,2]) if half == 0 else bytes([0,0xff])
        img[b+2] = 0x44; img[b+3] = 0xbb; img[b+4:b+6] = did; img[b+6] = 0xc0
        for k in range(40):
            tr = half*40 + k + 1
            bits = [0]*5; free = 0
            for sct in range(40):
                if (tr, sct) not in used:
                    free += 1; bits[sct//8] |= 1 << (sct % 8)
            o = b + 16 + k*6
            img[o] = free; img[o+1:o+6] = bytes(bits)
    open(out, 'wb').write(img)
make_d81([(b"ATTICTEST", open(sys.argv[1],'rb').read())], sys.argv[2])
