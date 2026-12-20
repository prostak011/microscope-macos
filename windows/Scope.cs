using System;
using System.IO;
using System.Drawing;
using System.Drawing.Imaging;
using System.Drawing.Drawing2D;
using System.Windows.Forms;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Collections.Generic;
using AForge.Video;
using AForge.Video.DirectShow;

sealed class Scope : Form {
 const int W=640,H=480,Stride=W*3;
 VideoCaptureDevice cam;
 readonly object gate=new object();
 Bitmap pending,view;
 byte[] history,best;
 List<byte[]> shots=new List<byte[]>();
 int target,scale,zoom,frames;
 double peak,score,bestScore;
 bool flip=true,noise=true,raw,focus,fill,full;
 volatile bool closed;
 Rectangle normal;
 RectangleF folderButton;
 string dir=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyPictures),"Микроскоп");
 string note="";
 DateTime until,last;
 Timer timer=new Timer();
 [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
 public Scope(){
  Text="Микроскоп X4"; Icon=Icon.ExtractAssociatedIcon(Application.ExecutablePath);
  BackColor=Color.Black;DoubleBuffered=true;MinimumSize=new Size(650,400);ClientSize=new Size(1024,720);
  timer.Interval=15;timer.Tick+=Tick;
  MouseMove+=(s,e)=>{Cursor=folderButton.Contains(e.Location)?Cursors.Hand:Cursors.Default;if(zoom!=0)Invalidate();};
  MouseClick+=(s,e)=>{if(folderButton.Contains(e.Location))OpenFolder();};
  MouseDoubleClick+=(s,e)=>{if(!folderButton.Contains(e.Location))Toggle();};
 }
 void Status(string s){note=s;until=DateTime.UtcNow.AddSeconds(3);Invalidate();}
 void OpenFolder(){try{Directory.CreateDirectory(dir);Process.Start("explorer.exe","\""+dir+"\"");}catch(Exception e){Status(e.Message);}}
 void Disconnect(){
  var old=cam;cam=null;
  if(old!=null){old.NewFrame-=Receive;old.SignalToStop();}
  lock(gate){if(pending!=null)pending.Dispose();pending=null;}
  if(view!=null)view.Dispose();view=null;history=null;target=0;shots.Clear();best=null;peak=0;Invalidate();
 }
 protected override void OnFormClosed(FormClosedEventArgs e){closed=true;timer.Stop();Disconnect();base.OnFormClosed(e);}
 static bool Match(string s){return s.ToLowerInvariant().Contains("vid_05e3&pid_f12a");}
 void Scan(){
  foreach(FilterInfo f in new FilterInfoCollection(FilterCategory.VideoInputDevice)){
   if(!Match(f.MonikerString))continue;
   var d=new VideoCaptureDevice(f.MonikerString);
   foreach(var cap in d.VideoCapabilities)if(cap.FrameSize.Width==W && cap.FrameSize.Height==H){d.VideoResolution=cap;break;}
   cam=d;cam.NewFrame+=Receive;last=DateTime.UtcNow;cam.Start();break;
  }
 }
 void Receive(object sender,NewFrameEventArgs e){
  lock(gate){
   if(closed||sender!=cam||pending!=null)return;
   pending=(Bitmap)e.Frame.Clone();
  }
 }
 int ticks;
 void Tick(object sender,EventArgs e){
  try{
   Bitmap b;lock(gate){b=pending;pending=null;}
   if(b!=null){using(b)ProcessFrame(b);last=DateTime.UtcNow;}
   if(++ticks%60==0){
    if(cam!=null&&(!cam.IsRunning||(DateTime.UtcNow-last).TotalSeconds>5))Disconnect();
    if(cam==null)Scan();Invalidate();
   }
  }catch(Exception ex){Disconnect();Status(ex.Message);}
 }
 static Bitmap ImageOf(byte[] data){
  Bitmap b=new Bitmap(W,H,PixelFormat.Format24bppRgb);
  var bits=b.LockBits(new Rectangle(0,0,W,H),ImageLockMode.WriteOnly,b.PixelFormat);
  Marshal.Copy(data,0,bits.Scan0,data.Length);b.UnlockBits(bits);return b;
 }
 static byte[] Read(Bitmap src,bool rotate){
  using(var b=new Bitmap(W,H,PixelFormat.Format24bppRgb)){
   using(var g=Graphics.FromImage(b))g.DrawImage(src,new Rectangle(0,0,W,H));
   if(rotate)b.RotateFlip(RotateFlipType.Rotate180FlipNone);
   var data=new byte[Stride*H];var bits=b.LockBits(new Rectangle(0,0,W,H),ImageLockMode.ReadOnly,b.PixelFormat);
   Marshal.Copy(bits.Scan0,data,0,data.Length);b.UnlockBits(bits);return data;
  }
 }
 static byte[] Sharp(byte[] p){
  byte[] result=(byte[])p.Clone();
  for(int i=Stride+3;i<p.Length-Stride-3;i+=3){
   if(i%Stride==0||i%Stride==Stride-3)continue;
   int j=i+1,d=4*p[j]-p[j-3]-p[j+3]-p[j-Stride]-p[j+Stride];
   if(Math.Abs(d)<12||p[j]>238)continue;
   d=Math.Max(-14,Math.Min(14,d/8));
   for(int k=i;k<i+3;k++)result[k]=(byte)Math.Max(0,Math.Min(255,p[k]+d));
  }return result;
 }
 void ProcessFrame(Bitmap b){
  byte[] p=Read(b,flip);
  if(noise&&!raw&&history!=null){
   for(int i=0;i<p.Length;i+=3){
    int d=Math.Abs(p[i]-history[i])+Math.Abs(p[i+1]-history[i+1])+Math.Abs(p[i+2]-history[i+2]);
    int t=Math.Max(0,Math.Min(6,(60-d)/6));
    for(int k=i;k<i+3;k++)p[k]=(byte)((p[k]*(8-t)+history[k]*t+4)/8);
   }
  }
  history=noise&&!raw?p:null;
  double sum=0;
  for(int y=160;y<320;y+=2)for(int x=214;x<426;x+=2){
   int i=y*Stride+x*3+1,dx=p[i]-p[i+6],dy=p[i]-p[i+Stride*2];sum+=dx*dx+dy*dy;
  }
  score=Math.Sqrt(sum);peak=Math.Max(peak,score);
  if(view!=null)view.Dispose();view=ImageOf(raw?p:Sharp(p));frames++;
  if(target!=0){
   shots.Add(p);if(best==null||score>bestScore){best=p;bestScore=score;}
   if(shots.Count==target){target=0;SaveShot();shots.Clear();best=null;}
  }
  Invalidate();
 }
 void SaveShot(){
  byte[] data=(byte[])best.Clone();
  if(scale==4)for(int i=0;i<data.Length;i+=3){
   int b=0,g=0,r=0,n=0;
   foreach(var f in shots){
    if(Math.Abs(f[i]-best[i])+Math.Abs(f[i+1]-best[i+1])+Math.Abs(f[i+2]-best[i+2])>42)continue;
    b+=f[i];g+=f[i+1];r+=f[i+2];n++;
   }
   if(n>0){data[i]=(byte)(b/n);data[i+1]=(byte)(g/n);data[i+2]=(byte)(r/n);}
  }
  Directory.CreateDirectory(dir);
  using(var src=ImageOf(Sharp(data)))using(var dst=new Bitmap(W*scale,H*scale,PixelFormat.Format24bppRgb)){
   using(var g=Graphics.FromImage(dst))using(var a=new ImageAttributes()){
    a.SetWrapMode(WrapMode.TileFlipXY);g.InterpolationMode=InterpolationMode.HighQualityBicubic;
    g.DrawImage(src,new Rectangle(0,0,dst.Width,dst.Height),0,0,W,H,GraphicsUnit.Pixel,a);
   }
   dst.Save(Path.Combine(dir,DateTime.Now.ToString("yyyy-MM-dd HH-mm-ss-fffffff")+" "+dst.Width+"x"+dst.Height+".png"),ImageFormat.Png);
  }
  Status("Сохранено в Изображения → Микроскоп");
 }
 void Shoot(int s){if(view==null||target!=0)return;scale=s;target=s==4?16:8;shots.Clear();best=null;}
 void Toggle(){
  if(!full){normal=Bounds;var bounds=Screen.FromControl(this).Bounds;WindowState=FormWindowState.Normal;FormBorderStyle=FormBorderStyle.None;Bounds=bounds;}
  else{FormBorderStyle=FormBorderStyle.Sizable;Bounds=normal;}
  full=!full;
 }
 protected override void OnKeyDown(KeyEventArgs e){
  switch(e.KeyCode){
   case Keys.S:Shoot(e.Shift?3:2);break;
   case Keys.M:Shoot(4);break;
   case Keys.O:OpenFolder();break;
   case Keys.H:focus=!focus;peak=0;break;
   case Keys.B:raw=!raw;history=null;break;
   case Keys.N:raw=false;noise=!noise;history=null;break;
   case Keys.R:if(target==0){flip=!flip;history=null;}break;
   case Keys.Z:zoom=zoom==0?4:zoom==4?8:0;break;
   case Keys.D4:zoom=zoom==4?0:4;break;
   case Keys.D8:zoom=zoom==8?0:8;break;
   case Keys.Space:fill=!fill;break;
   case Keys.F:Toggle();break;
   case Keys.Escape:if(zoom!=0)zoom=0;else if(full)Toggle();break;
  }Invalidate();base.OnKeyDown(e);
 }
 protected override void OnPaint(PaintEventArgs e){
  var g=e.Graphics;int w=ClientSize.Width,h=ClientSize.Height;
  if(w<1||h<1)return;
  if(view!=null){
   float s=fill?Math.Max(w/(float)W,h/(float)H):Math.Min(w/(float)W,h/(float)H);
   float ox=(w-W*s)/2,oy=(h-H*s)/2;
   g.DrawImage(view,ox,oy,W*s,H*s);
   if(zoom>0){
    var p=PointToClient(Cursor.Position);int side=Math.Min(360,Math.Min(w,h)/2);
    float size=side/(s*zoom),x=Math.Max(0,Math.Min(W-size,(p.X-ox)/s-size/2)),y=Math.Max(0,Math.Min(H-size,(p.Y-oy)/s-size/2));
    var box=new Rectangle(p.X>w/2?12:w-side-12,12,side,side);
    g.DrawImage(view,box,x,y,size,size,GraphicsUnit.Pixel);g.DrawRectangle(Pens.Aquamarine,box);
    g.DrawRectangle(Pens.Aquamarine,x*s+ox,y*s+oy,size*s,size*s);
   }
  }else TextRenderer.DrawText(g,"Подключите USB-микроскоп X4",Font,ClientRectangle,Color.White,TextFormatFlags.HorizontalCenter|TextFormatFlags.VerticalCenter);
  using(var bg=new SolidBrush(Color.FromArgb(165,0,0,0)))using(var f=new Font("Segoe UI",12,FontStyle.Bold,GraphicsUnit.Pixel)){
   string[] items={"S Фото","Shift+S Крупнее","M Макс.","H Резкость","N Шум","B Оригинал","F Экран","Пробел Кадр","Z Лупа"+(zoom>0?" "+zoom+"×":""),"R Поворот","O Папка"};
   bool[] on={target>0&&scale==2,target>0&&scale==3,target>0&&scale==4,focus,noise&&!raw,raw,full,fill,zoom>0,flip,false};
   float x=8,y=h-(w<1050?54:30);g.FillRectangle(bg,0,y-3,w,h-y+3);
   string msg=target>0?"Съёмка "+shots.Count+"/"+target:DateTime.UtcNow<until?note:focus?"Резкость центра "+(100*score/Math.Max(1,peak)).ToString("0")+"% от лучшего":"";
   if(msg.Length>0){g.FillRectangle(bg,0,y-27,w,24);g.DrawString(msg,f,Brushes.White,8,y-24);}
   for(int i=0;i<items.Length;i++){
    float width=g.MeasureString(items[i],f).Width+12;if(x+width>w){x=8;y+=24;}
    g.DrawString(items[i],f,on[i]?Brushes.Aquamarine:Brushes.White,x,y);
    if(i==items.Length-1)folderButton=new RectangleF(x,y,width,22);x+=width;
   }
  }
 }
 static void Check(bool ok){if(!ok)throw new Exception("Test failed");}
 void Test(){
  Check(Match("usb#VID_05E3&PID_F12A")&&!Match("usb#vid_aaaa&pid_f12a"));
  int devices=new FilterInfoCollection(FilterCategory.VideoInputDevice).Count;
  dir=Path.Combine(Path.GetTempPath(),Guid.NewGuid().ToString());Directory.CreateDirectory(dir);
  using(var src=new Bitmap(W,H)){
   using(var g=Graphics.FromImage(src)){g.Clear(Color.Black);g.FillRectangle(Brushes.White,0,0,320,240);}
   ProcessFrame(src);Check(view.GetPixel(500,400).R>245&&view.GetPixel(10,10).R<10);
   foreach(int s in new[]{2,3,4}){
    OnKeyDown(new KeyEventArgs(s==4?Keys.M:s==3?Keys.S|Keys.Shift:Keys.S));
    for(int j=0;j<(s==4?16:8);j++)ProcessFrame(src);
    var paths=Directory.GetFiles(dir,"*.png");Check(paths.Length==1);
    using(var img=new Bitmap(paths[0]))Check(img.Width==W*s&&img.Height==H*s&&img.GetPixel(500*s,400*s).R>245);
    File.Delete(paths[0]);
   }
   foreach(Keys k in new[]{Keys.N,Keys.H,Keys.Space,Keys.Z,Keys.Z,Keys.Escape,Keys.B,Keys.R}){
    OnKeyDown(new KeyEventArgs(k));ProcessFrame(src);
    using(var canvas=new Bitmap(Width,Height))DrawToBitmap(canvas,new Rectangle(0,0,Width,Height));
   }
   Disconnect();Check(view==null);ProcessFrame(src);Check(view!=null);
  }
  Directory.Delete(dir);Disconnect();
  File.WriteAllText("result.txt","PASS DirectShow enumeration ("+devices+"), USB ID filter, rotation, 3 PNG modes, preview rendering, controls and frame reset");
 }
 [STAThread] static int Main(string[] args){
  SetProcessDPIAware();Application.EnableVisualStyles();
  bool test=args.Length>0&&args[0]=="--test";
  Directory.SetCurrentDirectory(AppDomain.CurrentDomain.BaseDirectory);
  try{using(var app=new Scope()){
   if(test)app.Test();else{app.timer.Start();app.Toggle();Application.Run(app);}
  }return 0;}catch(Exception ex){if(test)File.WriteAllText("result.txt",ex.ToString());else MessageBox.Show(ex.Message);return 1;}
 }
}
