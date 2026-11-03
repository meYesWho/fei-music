"""Create original, matching vector UI illustrations for the music showcase."""
from pathlib import Path
OUT=Path(__file__).resolve().parents[1]/'assets'
FONT='Arial,PingFang SC,Microsoft YaHei,sans-serif'
def text(x,y,s,size=18,color='#78658d',weight='400'):
 return f'<text x="{x}" y="{y}" font-size="{size}" fill="{color}" font-weight="{weight}">{s}</text>'
def rect(x,y,w,h,fill='#ffffff',r=18):return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{fill}"/>'
def art(x,y,w,h):
 return f'''<svg x="{x}" y="{y}" width="{w}" height="{h}" viewBox="0 0 400 400"><rect width="400" height="400" rx="25" fill="url(#cover)"/><circle cx="285" cy="116" r="66" fill="#f5e9ff"/><path d="M0 290Q80 160 195 290T400 250V400H0Z" fill="#b69cdb"/><path d="M0 330Q120 250 230 335T400 310V400H0Z" fill="#9279bd"/><path d="M0 375Q110 300 245 370T400 350V400H0Z" fill="#7961a7"/><path d="M185 400 255 292" stroke="#decdf4" stroke-width="3"/><text x="28" y="55" font-size="12" fill="#fff" letter-spacing="4">FEIYANG MUSIC</text></svg>'''
def start(w,h):return f'''<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}"><defs><linearGradient id="cover" x2=".8" y2="1"><stop stop-color="#c8b3e5"/><stop offset="1" stop-color="#eadcf6"/></linearGradient></defs>{rect(0,0,w,h,'#f8f4fd',28)}<g font-family="{FONT}">'''
def save(name,s): (OUT/f'music-{name}.svg').write_text(s+'</g></svg>')
def nav(active):
 return rect(14,838,392,58,'#eee5f7',20)+''.join(text(x,872,label,13,'#76549d' if active==label else '#a18eaf') for x,label in [(40,'发现'),(139,'歌单'),(235,'播放'),(330,'我的')])
# Phone player: original landscape artwork instead of a real album photo.
s=start(420,910)+text(30,67,'‹',35)+text(140,61,'正在播放',16)+text(363,60,'···',25)
s+=art(38,105,344,344)+text(34,503,'沿途的光',29,'#503969','700')+text(35,532,'慧声飞扬 · 音乐时刻',14)+text(357,506,'♡',30,'#9877bf')
s+=text(35,589,'让旋律陪你走过每一段路',18,'#765398','600')+text(35,624,'把喜欢的声音，留在此刻',16,'#b29bc6')
s+=rect(35,667,350,4,'#e1d2ef',2)+rect(35,667,140,4,'#9d7bc2',2)+'<circle cx="175" cy="669" r="7" fill="#9672be"/>'+text(35,699,'01:28',11)+text(351,699,'04:12',11)
s+=text(42,769,'⇄',25)+text(113,769,'Ⅰ◀',24)+ '<circle cx="210" cy="759" r="37" fill="#d9c5ee"/>'+text(197,769,'Ⅱ',30,'#725098')+text(282,769,'▶Ⅰ',24)+text(355,769,'≡',25)+nav('播放')
save('player',s)
s=start(420,910)+text(28,66,'慧声飞扬',27,'#503969','700')+text(30,96,'今天，想听些什么？',14)+rect(26,124,368,43,'#eee5f7',22)+text(45,152,'⌕  搜索歌曲、歌手或歌单',13)
s+=art(26,188,368,223)+rect(41,334,170,54,'#ffffffc9',14)+text(55,357,'为你推荐',17,'#674484','600')+text(55,377,'让喜欢的旋律继续',11)
s+=text(28,459,'精选歌单',22,'#513b67','600')
for x,y,title,color in [(26,483,'独处时光','#d9c8ef'),(221,483,'沿途风景','#e6d6f2'),(26,674,'午后微风','#ddd5ee'),(221,674,'晚安旋律','#e7cfe9')]:
 s+=rect(x,y,173,125,color,16)+text(x+63,y+78,'♫',47,'#a48abd')+text(x,y+153,title,15)
s+=nav('发现');save('home',s)
s=start(420,910)+ '<circle cx="59" cy="67" r="29" fill="#dfcaef"/>'+text(46,76,'♫',26,'#9672b8')+text(102,63,'我的音乐',24,'#503969','700')+text(103,89,'收藏每一次心动',12)
for x,y,label,sub,symbol in [(25,132,'我喜欢','收藏的歌曲','♡'),(219,132,'最近播放','重温熟悉旋律','◷'),(25,238,'本地音乐','手机里的好声音','♫'),(219,238,'已下载','随时随地听','↓')]:
 s+=rect(x,y,176,88,'#fff',17)+text(x+17,y+36,symbol,25,'#9b7cbb')+text(x+57,y+33,label,16,'#68507c','600')+text(x+57,y+57,sub,10)
s+=rect(25,354,370,57,'#e8dcf6',18)+text(67,390,'⇄  导入 QQ / 网易云歌单',16,'#81609e')+text(28,468,'我的歌单',21,'#503969','600')+text(357,468,'+',25)
for y,title,count in [(493,'日常循环','32 首歌曲'),(592,'一路向前','18 首歌曲'),(691,'收藏的晚风','26 首歌曲')]:
 s+=rect(25,y,370,83,'#fff',15)+rect(37,y+11,61,61,'#e5d5f2',11)+text(55,y+51,'♫',27,'#a386bb')+text(116,y+34,title,16,'#6b4c82')+text(116,y+58,count,11)+text(361,y+47,'›',22)
s+=nav('歌单');save('library',s)
s=start(420,910)+text(28,66,'‹',35)+text(175,61,'设置',23,'#503969','600')
for y,label,sub in [(112,'账号与同步','歌单与收藏'),(222,'播放设置','模式、音质与定时停止'),(332,'歌词设置','字号、翻译与显示'),(442,'外观设置','按你的习惯调整'),(552,'下载与缓存','管理本地内容'),(662,'关于慧声飞扬','版本与更新')]:
 s+=rect(25,y,370,90,'#fff',18)+rect(41,y+21,46,46,'#eee3f8',13)+text(54,y+51,'✧',22,'#9d79ba')+text(106,y+37,label,17,'#65477e','600')+text(106,y+62,sub,11)+text(363,y+53,'›',22)
s+=nav('我的');save('settings',s)
s=start(1440,900)+text(35,59,'‹',37)+text(88,51,'沿途的光',23,'#59406e','600')+text(89,77,'慧声飞扬 · 音乐时刻',12)+art(55,121,533,533)
s+=text(66,700,'每一段路，都有一首歌。',20,'#8662a4')+rect(63,750,514,5,'#e3d4ef',3)+rect(63,750,201,5,'#a483c4',3)+text(63,780,'01:28',12)+text(542,780,'04:12',12)+text(130,837,'⇄',29)+text(242,837,'Ⅰ◀',26)+'<circle cx="332" cy="827" r="35" fill="#decbef"/>'+text(321,837,'Ⅱ',27,'#81609e')+text(411,837,'▶Ⅰ',26)+text(536,837,'≡',28)
lines=['沿途的光落在肩上','听见风，轻轻地唱','让旋律陪你走过每一段路','把喜欢的声音，留在此刻','走过人海，走过远方','每次回望，都有回响','下一首歌，会在路上']
for i,line in enumerate(lines):s+=text(680,180+i*94,line,31 if i==2 else 27,'#77539a' if i==2 else '#baa5cc','600' if i==2 else '400')
s+=rect(1280,35,123,32,'#eee3f7',16)+text(1299,57,'平板播放',12,'#9e82b2');save('tablet',s)
