import struct, sys, uuid, pathlib

def inspect(data):
    magic,cpu,_,kind,count,span=struct.unpack_from('<6I',data)
    if (magic,cpu,kind)!=(0xfeedfacf,0x100000c,2) or 32+span>len(data): raise ValueError('not thin arm64 executable')
    pos=32; versions=[]; ids=[]; strong=[]; weak=[]
    for _ in range(count):
        cmd,n=struct.unpack_from('<II',data,pos)
        if n<8 or pos+n>32+span: raise ValueError('invalid command')
        if cmd==27: ids.append(str(uuid.UUID(bytes=data[pos+8:pos+24])))
        if cmd==50: versions.append(struct.unpack_from('<III',data,pos+8))
        if cmd in (12,0x80000018,0x8000001f,0x80000023,0x20):
            offset=struct.unpack_from('<I',data,pos+8)[0]
            name=data[pos+offset:pos+n].split(b'\0')[0].decode()
            if not name: raise ValueError('empty library')
            (weak if cmd==0x80000018 else strong).append(name)
        pos+=n
    if pos!=32+span or len(ids)!=1 or len(versions)!=1 or not strong: raise ValueError('missing metadata')
    print('UUID',ids[0], 'platform, minOS, sdk',versions, 'strong',len(strong), 'weak',len(weak))
    for name in strong+weak:
        if 'DarwinFoundation' in name: print('required' if name in strong else 'optional',name)
    if versions[0][:2]!=(2,16<<16): raise ValueError('not built for iOS 16.0')
    if any('DarwinFoundation' in name for name in strong): raise ValueError('required DarwinFoundation')
    return ids[0],strong,weak

if __name__=='__main__': inspect(pathlib.Path(sys.argv[1]).read_bytes())
