from pathlib import Path
import base64,gzip,struct,subprocess,io
from PIL import Image,ImageDraw,ImageFont
DIR=Path(__file__).parent.resolve()
def write(name,s): (DIR/name).write_bytes((s+'\0').encode('utf-16le'))
script=(DIR/'launcher.ps1').read_text(encoding='utf-8')
# Keep the bootstrap command short. The compressed PowerShell source is stored
# as a PE overlay: [gzip payload][uint64 length][8-byte magic]. This avoids the
# Windows 32767-character command-line limit as the launcher grows.
payload=gzip.compress(script.encode('utf-8'),mtime=0)
magic=b'9RPSV001'
wrapper="$b=[IO.File]::ReadAllBytes($env:ROUTERDESKTOP_EXE);$n=[BitConverter]::ToInt64($b,$b.Length-16);$o=$b.Length-16-$n;if($o-lt 0-or[Text.Encoding]::ASCII.GetString($b,$b.Length-8,8)-ne'9RPSV001'){throw'Uszkodzony pakiet launchera'};$m=[IO.MemoryStream]::new($b,[int]$o,[int]$n,$false);$g=[IO.Compression.GZipStream]::new($m,[IO.Compression.CompressionMode]::Decompress);$r=[IO.StreamReader]::new($g,[Text.Encoding]::UTF8);try{&([ScriptBlock]::Create($r.ReadToEnd()))}finally{$r.Dispose();$g.Dispose();$m.Dispose()}"
encoded=base64.b64encode(wrapper.encode('utf-16le')).decode()
cmd='powershell.exe -NoLogo -NoProfile -STA -EncodedCommand '+encoded
assert len(cmd)<32767,len(cmd)
write('cmdline.bin',cmd)
write('envexe.bin','ROUTERDESKTOP_EXE')
write('envargs.bin','ROUTERDESKTOP_ARGS')
write('pssuffix.bin',r'\WindowsPowerShell\v1.0\powershell.exe')
write('errtitle.bin','9Router Desktop Setup')
write('errtext.bin','Nie można uruchomić Windows PowerShell. Kod instalatora nie został wykonany.')
subprocess.run(['as','--64','stub.S','-o','stub.o'],cwd=DIR,check=True)
subprocess.run(['objcopy','-O','binary','-j','.text','stub.o','stub.bin'],cwd=DIR,check=True)
raw=(DIR/'stub.bin').read_bytes()
assert len(raw)==0x20000, len(raw)
# Icon: original geometric routing motif.
im=Image.new('RGBA',(256,256),(0,0,0,0))
d=ImageDraw.Draw(im)
d.rounded_rectangle((8,8,248,248),radius=52,fill=(22,32,49,255),outline=(57,115,214,255),width=7)
d.line((58,128,112,128,174,64),fill=(83,153,255,255),width=20,joint='curve')
d.line((112,128,174,192),fill=(83,153,255,255),width=20,joint='curve')
for x,y in [(58,128),(183,56),(183,200)]:
 d.ellipse((x-19,y-19,x+19,y+19),fill=(220,239,255,255),outline=(83,153,255,255),width=6)
icon=io.BytesIO();im.save(icon,format='PNG');png=icon.getvalue()
# Standard Windows resource tree: RT_ICON=3 and RT_GROUP_ICON=14.
# layout: root 0, two type directories 32/56, two name dirs 80/104,
# data entries 128/144; payload at 160.
rv=0x21000
group=struct.pack('<HHHBBBBHHIH',0,1,1,0,0,0,0,1,32,len(png),1)
res=bytearray(160)
def directory(off,entries):
 struct.pack_into('<IIHHHH',res,off,0,0,0,0,0,len(entries))
 for i,(ident,target,sub) in enumerate(entries):
  struct.pack_into('<II',res,off+16+i*8,ident,target|(0x80000000 if sub else 0))
directory(0,[(3,32,1),(14,56,1)])
directory(32,[(1,80,1)])
directory(56,[(1,104,1)])
directory(80,[(1033,128,0)])
directory(104,[(1033,144,0)])
struct.pack_into('<IIII',res,128,rv+160,len(png),0,0)
struct.pack_into('<IIII',res,144,rv+160+len(png),len(group),0,0)
res+=png+group
# PE32+ header, AMD64, GUI subsystem. Separate RX code, RW data/imports, R resources.
# All executable references are RIP-relative; no runtime absolute image addresses.
def align(x,a): return (x+a-1)&~(a-1)
def p(fmt,*v): return struct.pack('<'+fmt,*v)
sections=[('.text',0x1000,raw[:0x1000],0x60000020),('.data',0x2000,raw[0x1000:0x1f000],0xc0000040),('.idata',0x20000,raw[0x1f000:0x20000],0xc0000040),('.rsrc',rv,bytes(res),0x40000040),('.reloc',0x22000,struct.pack('<IIHH',0x1000,12,0,0),0x42000040)]
# Resolve IAT RVA from assembler's symbols.
nm=subprocess.check_output(['nm','-n','stub.o'],cwd=DIR,text=True)
syms={line.split()[-1]:int(line.split()[0],16) for line in nm.splitlines() if len(line.split())>=3}
iat=syms['iat_kernel']+0x1000
iat_end=syms['dll_kernel']+0x1000
headers=bytearray(0x80)
headers[:2]=b'MZ';struct.pack_into('<I',headers,0x3c,0x80)
headers+=b'PE\0\0'
headers+=p('HHIIIHH',0x8664,len(sections),0,0,0,240,0x0022)
sizeheaders=align(0x80+4+20+240+40*len(sections),0x200)
sizeimage=align(sections[-1][1]+len(sections[-1][2]),0x1000)
opt=p('HBBIIIIIQIIHHHHHHIIIIHHQQQQII',0x20b,0,1,0x1000,sum(align(len(d),512) for _,_,d,_ in sections[1:]),0,0x1000,0x1000,0x140000000,0x1000,0x200,6,0,0,0,6,0,0,sizeimage,sizeheaders,0,2,0x8160,0x100000,0x1000,0x100000,0x1000,0,16)
assert len(opt)==112
dirs=[(0,0)]*16
dirs[1]=(0x20000,60);dirs[2]=(rv,len(res));dirs[12]=(iat,iat_end-iat);dirs[5]=(0x22000,12)
opt+=b''.join(p('II',*x) for x in dirs)
assert len(opt)==240
headers+=opt
body=bytearray();filepos=sizeheaders
for name,rva,data,flags in sections:
 padded=align(len(data),512)
 headers+=p('8sIIIIIIHHI',name.encode(),len(data),rva,padded,filepos,0,0,0,0,flags)
 body+=data+bytes(padded-len(data));filepos+=padded
headers+=bytes(sizeheaders-len(headers))
out=DIR.parent/'9Router_Desktop_Setup_x64.exe'
out.write_bytes(headers+body+payload+struct.pack('<Q',len(payload))+magic)
print(out, out.stat().st_size, 'command characters',len(cmd))
# Verify embedded code decompresses exactly.
blob=out.read_bytes()
assert blob[-8:]==magic
stored_len=struct.unpack('<Q',blob[-16:-8])[0]
assert gzip.decompress(blob[-16-stored_len:-16]).decode()==script
