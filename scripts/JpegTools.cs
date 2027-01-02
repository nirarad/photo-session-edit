using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading.Tasks;

// Saves changed pixels as a baseline JPEG with the quality tables, color profile and metadata of the original JPEG,
// so untouched areas stay practically identical. Full color resolution (4:4:4).
// Save(changed picture, original JPEG, output JPEG)
public static class JpegTools {
 static readonly int[] ZZ={0,1,8,16,9,2,3,10,17,24,32,25,18,11,4,5,12,19,26,33,40,48,41,34,27,20,13,6,7,14,21,28,35,42,49,56,57,50,43,36,29,22,15,23,30,37,44,51,58,59,52,45,38,31,39,46,53,60,61,54,47,55,62,63};
 static byte[] Hx(string s){ var r=new byte[s.Length/2]; for(int i=0;i<r.Length;i++) r[i]=Convert.ToByte(s.Substring(2*i,2),16); return r; }
 static byte[] DCb={0,1,5,1,1,1,1,1,1,0,0,0,0,0,0,0}, DCv={0,1,2,3,4,5,6,7,8,9,10,11};
 static byte[] ACb={0,2,1,3,3,2,4,3,5,5,4,4,0,0,1,0x7d};
 static byte[] ACv=Hx("01020300041105122131410613516107227114328191a1082342b1c11552d1f02433627282090a161718191a25262728292a3435363738393a434445464748494a535455565758595a636465666768696a737475767778797a838485868788898a92939495969798999aa2a3a4a5a6a7a8a9aab2b3b4b5b6b7b8b9bac2c3c4c5c6c7c8c9cad2d3d4d5d6d7d8d9dae1e2e3e4e5e6e7e8e9eaf1f2f3f4f5f6f7f8f9fa");
 static void Huff(byte[] b,byte[] v,int[] c,int[] l){ int k=0,cd=0; for(int i=0;i<16;i++){ for(int j=0;j<b[i];j++){ c[v[k]]=cd++; l[v[k]]=i+1; k++; } cd<<=1; } }
 static ulong acc; static int nb; static Stream S;
 static void Put(int c,int l){ acc=(acc<<l)|(uint)(c&((1<<l)-1)); nb+=l; while(nb>=8){ byte b=(byte)(acc>>(nb-8)); S.WriteByte(b); if(b==255) S.WriteByte(0); nb-=8; } acc&=(1UL<<nb)-1; }
 static int Cat(int v){ v=Math.Abs(v); int n=0; while(v>0){n++;v>>=1;} return n; }

 public static string Save(string pix,string orig,string dst){
  if(!(orig.EndsWith(".jpg",StringComparison.OrdinalIgnoreCase)||orig.EndsWith(".jpeg",StringComparison.OrdinalIgnoreCase))) throw new Exception("The original must be a JPEG: "+orig);
  byte[] f=File.ReadAllBytes(orig); var segs=new List<byte[]>(); var q=new int[4][]; int[] tq={0,1,1}; int p=2; string info=""; bool sub=false;
  while(true){ if(f[p]!=255) throw new Exception("marker"); int m=f[p+1], L=(f[p+2]<<8)+f[p+3];
   if(m==0xDA) break;
   if(m==0xDB){ int o=p+4; while(o<p+2+L){ int pq=f[o]>>4,id=f[o]&15; o++; q[id]=new int[64]; for(int i=0;i<64;i++){ q[id][i]=pq==0?f[o++]:(f[o++]<<8)+f[o++]; } } }
   else if(m==0xC0||m==0xC2||m==0xC1){ for(int i=0;i<3;i++) tq[i]=f[p+12+3*i]; sub=f[p+11]!=f[p+14]; info+="orig sampling "+f[p+11].ToString("x"); }
   else if(m>=0xE0&&m<=0xEF&&m!=0xED||m==0xFE){ var sg=new byte[L+2]; Array.Copy(f,p,sg,0,L+2);
     if(m==0xE1&&sg[4]=='E'&&sg[5]=='x'){ bool le=sg[10]=='I'; int t=10; Func<int,int,int> rd=(at,n)=>{int v=0; for(int i=0;i<n;i++) v|=sg[at+i]<<(8*(le?i:n-1-i)); return v;}; int i0=t+rd(t+4,4), cnt=rd(i0,2), nx=i0+2+12*cnt; for(int i=0;i<4;i++) sg[nx+i]=0; }
     segs.Add(sg); }
   p+=2+L; }
  if(q[tq[0]]==null||q[tq[1]]==null||q[tq[2]]==null) throw new Exception("Unsupported JPEG: "+orig);
  // Originals with reduced color resolution (4:2:0, most phones) have coarse color tables. At full resolution those would smear color edges in areas nobody changed, so the color tables get finer.
  if(sub){ Func<int[],int[]> fine=t=>Array.ConvertAll(t,v=>Math.Max(1,v/3)); q=new[]{q[tq[0]],fine(q[tq[1]]),fine(q[tq[2]]),null}; tq=new[]{0,1,2}; }
  Bitmap b0=new Bitmap(pix); int w=b0.Width,h=b0.Height; byte[] A; int st; using(b0) using(var b=b0.Clone(new Rectangle(0,0,w,h),PixelFormat.Format24bppRgb)){ var d=b.LockBits(new Rectangle(0,0,w,h),ImageLockMode.ReadOnly,PixelFormat.Format24bppRgb); st=d.Stride; A=new byte[st*h]; Marshal.Copy(d.Scan0,A,0,A.Length); b.UnlockBits(d); }
  int bw=(w+7)/8,bh=(h+7)/8; var C=new short[bh][];
  var ct=new double[8,8]; for(int u=0;u<8;u++) for(int x=0;x<8;x++) ct[u,x]=(u==0?Math.Sqrt(.125):.5)*Math.Cos((2*x+1)*u*Math.PI/16);
  Parallel.For(0,bh,by=>{ var R=new short[bw*192]; var s=new double[3,64]; var t=new double[64];
   for(int bx=0;bx<bw;bx++){ for(int y=0;y<8;y++) for(int x=0;x<8;x++){ int o=Math.Min(h-1,by*8+y)*st+Math.Min(w-1,bx*8+x)*3; double B=A[o],G=A[o+1],Rr=A[o+2]; s[0,y*8+x]=.299*Rr+.587*G+.114*B-128; s[1,y*8+x]=-.168735892*Rr-.331264108*G+.5*B; s[2,y*8+x]=.5*Rr-.418687589*G-.081312411*B; }
    for(int c=0;c<3;c++){ var Q=q[tq[c]]; for(int y=0;y<8;y++) for(int u=0;u<8;u++){ double v=0; for(int x=0;x<8;x++) v+=ct[u,x]*s[c,y*8+x]; t[y*8+u]=v; }
     for(int z=0;z<64;z++){ int n=ZZ[z],u=n&7,vv=n>>3; double v=0; for(int y=0;y<8;y++) v+=ct[vv,y]*t[y*8+u]; R[bx*192+c*64+z]=(short)Math.Max(-1023,Math.Min(1023,Math.Round(v/Q[z]))); } } } C[by]=R; });
  int[] dc=new int[256],dl=new int[256],ac=new int[256],al=new int[256]; Huff(DCb,DCv,dc,dl); Huff(ACb,ACv,ac,al);
  using(var ms=new BufferedStream(File.Create(dst),1<<20)){ S=ms; acc=0; nb=0; Action<byte[]> W=x=>ms.Write(x,0,x.Length); W(new byte[]{255,0xD8}); foreach(var g in segs) W(g);
   for(int i=0;i<4;i++) if(q[i]!=null){ W(new byte[]{255,0xDB,0,67,(byte)i}); for(int k=0;k<64;k++) ms.WriteByte((byte)q[i][k]); }
   W(new byte[]{255,0xC0,0,17,8,(byte)(h>>8),(byte)h,(byte)(w>>8),(byte)w,3,1,0x11,(byte)tq[0],2,0x11,(byte)tq[1],3,0x11,(byte)tq[2]});
   W(new byte[]{255,0xC4,0,31,0}); W(DCb); W(DCv); W(new byte[]{255,0xC4,0,181,0x10}); W(ACb); W(ACv); W(new byte[]{255,0xDA,0,12,3,1,0,2,0,3,0,0,63,0});
   var pr=new int[3]; for(int by=0;by<bh;by++) for(int bx=0;bx<bw;bx++) for(int c=0;c<3;c++){ var R=C[by]; int o=bx*192+c*64; int df=R[o]-pr[c]; pr[c]=R[o]; int n=Cat(df); Put(dc[n],dl[n]); if(n>0) Put(df<0?df-1:df,n);
     int run=0; for(int z=1;z<64;z++){ int v=R[o+z]; if(v==0){run++;continue;} while(run>15){Put(ac[0xF0],al[0xF0]);run-=16;} n=Cat(v); Put(ac[run*16+n],al[run*16+n]); Put(v<0?v-1:v,n); run=0; } if(run>0) Put(ac[0],al[0]); }
   if(nb>0) Put((1<<(8-nb))-1,8-nb); W(new byte[]{255,0xD9}); }
  return info+", segments kept "+segs.Count; }
}