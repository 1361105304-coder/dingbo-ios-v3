from PIL import Image, ImageDraw
from pathlib import Path
S=2048
im=Image.new('RGB',(S,S),'#2559E9')
d=ImageDraw.Draw(im)
# single clean geometric silhouette: two quadratic contours built from sample points
def q(a,b,c,n=120):
    return [((1-t)**2*a[0]+2*(1-t)*t*b[0]+t*t*c[0],(1-t)**2*a[1]+2*(1-t)*t*b[1]+t*t*c[1]) for t in [i/n for i in range(n+1)]]
top=q((410,1024),(1024,310),(1638,1024))
bottom=q((1638,1024),(1024,1738),(410,1024))
d.polygon(top+bottom,fill='#FFFFFF')
d.ellipse((793,793,1255,1255),fill='#2559E9')
d.ellipse((939,939,1109,1109),fill='#FFFFFF')
# small mint notification indicator separate from eye
d.ellipse((1475,462,1635,622),fill='#B8FFDC')
out=Path(__file__).resolve().parent.parent/'ios/DingBo/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png'
im.resize((1024,1024),Image.Resampling.LANCZOS).save(out,optimize=True)
print(out)
