"""Render original guide illustrations. Requires librsvg and ImageMagick for GIF."""
from pathlib import Path
from subprocess import run
from tempfile import TemporaryDirectory
from math import sin, pi

HERE = Path(__file__).resolve().parent
BG, WHITE, SOFT, MINT, BLUE = '#101c2c', '#eff4ef', '#b5c8d4', '#85ead2', '#72b8ff'

def text(x, y, value, size, color=WHITE, weight=400, family='sans-serif'):
	return f'<text x="{x}" y="{y}" fill="{color}" font-family="{family}" font-size="{size}" font-weight="{weight}">{value}</text>'

def rect(x, y, w, h, fill, r=0, stroke='none'):
	return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{fill}" stroke="{stroke}"/>'

def svg(w, h, title, body):
	return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="{w}" height="{h}" role="img"><title>{title}</title>{body}</svg>\n'

def display(x,y,w,h,lower=False):
	# Contour lines clipped to the OLED area. Same motif across the hinge.
	name='lower' if lower else 'upper'; lines=''
	for i in range(15):
		points=' '.join(f'{x+j*w/40:.1f},{y+h*(.60+.17*sin(j/9+i*.09)+.13*sin(j/6-i*.14))+(i-7)*4:.1f}' for j in range(41))
		lines+=f'<polyline points="{points}" fill="none" stroke="{MINT if lower else BLUE}" opacity="{.26+i*.035:.2f}" stroke-width="1.8"/>'
	return rect(x-5,y-5,w+10,h+10,'#25374b',10,'#7290a2')+f'<defs><clipPath id="{name}">{rect(x,y,w,h,"white",6)}</clipPath></defs>'+rect(x,y,w,h,'#173f48' if lower else '#18314b',6)+f'<g clip-path="url(#{name})">{lines}</g>'

def keyboard(x,y,w,h):
	s=rect(x,y,w,h,'#344556',7,'#94a8b4'); dx=(w-16)/13
	for row in range(4):
		for col in range(13):s+=rect(x+8+col*dx,y+5+row*h*.13,dx-2,h*.1,'#182837',1)
	return s+rect(x+w*.34,y+h*.62,w*.32,h*.29,'#2b3b4b',3,'#708595')

hero=rect(0,0,1040,320,BG,18)+rect(30,33,4,248,MINT)+text(56,60,'FIELD GUIDE     /     LINUX HARDWARE',18,MINT,600,'monospace')+text(53,139,'Zenbook Duo',68,WHITE,700)+text(56,187,'Two displays. One workspace.',30,SOFT)+text(56,249,'01   IDENTIFY     /     02   CONFIGURE     /     03   VERIFY',14,MINT,500,'monospace')+display(667,28,264,96)+display(667,137,264,96,True)+keyboard(684,251,231,52)
(HERE/'guide-cover.svg').write_text(svg(1040,320,'Linux field guide for the ASUS Zenbook Duo',hero))

def frame(t):
	s=rect(0,0,720,240,BG,14)+display(31,25,190,77)+display(31,115,190,77,True)
	# Sliding the opaque keyboard off the lower panel reveals the second display.
	s+=keyboard(26+int(58*t),110+int(83*t),200-int(38*t),87-int(49*t))
	labels=('01 / DOCKED','USB keyboard','Lower screen off') if t<.5 else ('02 / LIFTED','Bluetooth keyboard','Lower screen on')
	return svg(720,240,'Docked USB and lifted Bluetooth keyboard states',s+text(310,70,labels[0],19,MINT,600,'monospace')+text(307,119,labels[1],33,WHITE,700)+text(310,161,labels[2],23,SOFT)+text(310,202,'UX8407AA  /  SCHEMATIC',14,BLUE,400,'monospace'))

with TemporaryDirectory(dir=HERE) as tmp:
	d=Path(tmp); args=[]
	for i in range(11):
		t=(1-sin(pi/2+i*pi/10))/2; src=d/f'{i}.svg'; png=d/f'{i}.png'; src.write_text(frame(t));run(['rsvg-convert',str(src),'-o',str(png)],check=True);args+=['-delay',str(160 if i in (0,10) else 8),str(png)]
	run(['magick',*args,'-layers','Optimize','-loop','1',str(HERE/'keyboard-handoff.gif')],check=True)
(HERE/'keyboard-handoff-still.svg').write_text(svg(720,480,'Keyboard handoff: both states',frame(0).replace('<svg ','<svg x="0" y="0" ',1)+frame(1).replace('<svg ','<svg x="0" y="240" ',1).replace('id="upper"','id="upper2"').replace('#upper)','#upper2)').replace('id="lower"','id="lower2"').replace('#lower)','#lower2)')))
