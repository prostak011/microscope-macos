static void smoothFrame(unsigned char *dst,const unsigned char *src,const unsigned char *prev,size_t stride,int width,int height){
 if(!prev){memcpy(dst,src,stride*height);return;}
 for(int y=0;y<height;y++)for(int x=0;x<width;x++){
 size_t i=y*stride+4*x;
 int l=x?4:0,r=x+1<width?4:0,u=y?stride:0,d=y+1<height?stride:0;
 const unsigned char *a=src+i,*b=prev+i;
 int delta=abs(a[1]-b[1])*2+abs(a[0]-b[0])+abs(a[2]-b[2]);
 int neighbors=abs(a[1-l]-b[1-l])+abs(a[1+r]-b[1+r])+abs(a[1-u]-b[1-u])+abs(a[1+d]-b[1+d]);
 int mix=MAX(0,MIN(208, (100-delta-neighbors)*3));
 for(int c=0;c<3;c++)dst[i+c]=(a[c]*(256-mix)+b[c]*mix+128)>>8;
 dst[i+3]=255;
 }}
