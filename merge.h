static NSData *mergeFrames(NSArray<NSData*> *shots,int anchor,int stride,int width,int height){
 NSData *ref=shots[anchor]; const unsigned char *a=ref.bytes;
 const unsigned char *other[16];int dx[16],dy[16],n=0;
 for(NSData *shot in shots){
 if(shot==ref||shot.length!=ref.length||n>=16)continue;
 const unsigned char *b=shot.bytes;
 double best=1e12;int bx=0,by=0;
 for(int v=-4;v<=4;v++)for(int u=-4;u<=4;u++){
 int error=0,num=0;
 for(int y=12;y<height-12;y+=7)for(int x=12;x<width-12;x+=7){
 int i=y*stride+4*x+1;
 error+=MIN(40,abs(a[i]-b[i+v*stride+4*u]));num++;}
 double metric=(double)error/MAX(num,1)+0.035*(abs(u)+abs(v));
 if(metric<best){best=metric;bx=u;by=v;}}
 if(best<14){dx[n]=bx;dy[n]=by;other[n++]=b;}
 }
 NSMutableData *out=[ref mutableCopy];unsigned char *dst=out.mutableBytes;
 for(int y=0;y<height;y++)for(int x=0;x<width;x++){
 int i=y*stride+4*x;
 int sum[3]={24*a[i],24*a[i+1],24*a[i+2]},weight=24;
 for(int k=0;k<n;k++){
 if((unsigned)(x+dx[k])>=width||(unsigned)(y+dy[k])>=height)continue;
 const unsigned char *b=other[k]+i+dy[k]*stride+4*dx[k];
 int delta=abs(a[i]-b[0])+2*abs(a[i+1]-b[1])+abs(a[i+2]-b[2]);
 int q=MIN(24,72-delta);if(q<=0)continue;
 weight+=q;for(int c=0;c<3;c++)sum[c]+=q*b[c];}
 for(int c=0;c<3;c++)dst[i+c]=(sum[c]+weight/2)/weight;
 }
 return out;
}
