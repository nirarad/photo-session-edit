using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
using System.Threading.Tasks;

// Background-only lighting effects. White in the mask = protected, never changed.
// Inside this class positions are in photo heights: x = 0..width/height, y = 0..1.
public class EffectTools {
  public int W, H, Stride; public byte[] A; byte[] K; public double Aspect;
  // Line where the backdrop meets the ground (x,y pairs in photo heights). Null = no ground in the picture.
  public double[] Ground;

  static byte[] Load(string file, out int w, out int h, out int st) {
    using (var b0 = new Bitmap(file)) using (var b = new Bitmap(b0.Width, b0.Height, PixelFormat.Format24bppRgb)) {
      using (var g = Graphics.FromImage(b)) g.DrawImage(b0, new Rectangle(0, 0, b0.Width, b0.Height), 0, 0, b0.Width, b0.Height, GraphicsUnit.Pixel);
      w = b.Width; h = b.Height; var d = b.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format24bppRgb); st = d.Stride; var a = new byte[st * h]; Marshal.Copy(d.Scan0, a, 0, a.Length); b.UnlockBits(d); return a;
    }
  }
  public EffectTools(string image, string mask) {
    A = Load(image, out W, out H, out Stride); int w, h, st; K = Load(mask, out w, out h, out st); Aspect = (double)W / H;
    if (w != W || h != H) throw new Exception("The mask is " + w + "x" + h + " but the photo is " + W + "x" + H + ". Make the mask from this same picture.");
  }
  public void SavePng(string file) {
    using (var b = new Bitmap(W, H, PixelFormat.Format24bppRgb)) { var d = b.LockBits(new Rectangle(0, 0, W, H), ImageLockMode.WriteOnly, PixelFormat.Format24bppRgb); Marshal.Copy(A, 0, d.Scan0, A.Length); b.UnlockBits(d); b.Save(file, ImageFormat.Png); }
  }

  double GroundY(double x) {
    if (Ground == null) return 99; int n = Ground.Length; if (x <= Ground[0]) return Ground[1];
    for (int i = 2; i < n; i += 2) if (x <= Ground[i]) return Ground[i - 1] + (Ground[i + 1] - Ground[i - 1]) * (x - Ground[i - 2]) / (Ground[i] - Ground[i - 2]);
    return Ground[n - 1];
  }
  static double Smooth(double a, double b, double v) { double t = Math.Max(0, Math.Min(1, (v - a) / (b - a))); return t * t * (3 - 2 * t); }
  static byte Clip(double v) { return (byte)Math.Max(0, Math.Min(255, v + 0.5)); }
  static double Lin(double v) { v /= 255; return v <= .04045 ? v / 12.92 : Math.Pow((v + .055) / 1.055, 2.4); }
  static double Srgb(double v) { v = v < 0 ? 0 : v > 1 ? 1 : v; return 255 * (v <= .0031308 ? v * 12.92 : 1.055 * Math.Pow(v, 1 / 2.4) - .055); }

  // ---- smooth noise
  int[] P;
  void Seed(int s) { var r = new Random(s); P = new int[512]; var a = new int[256]; for (int i = 0; i < 256; i++) a[i] = i; for (int i = 255; i > 0; i--) { int j = r.Next(i + 1), t = a[i]; a[i] = a[j]; a[j] = t; } for (int i = 0; i < 512; i++) P[i] = a[i & 255]; }
  static double Fade(double t) { return t * t * t * (t * (t * 6 - 15) + 10); }
  static double Grad(int h, double x, double y) { double a = h * (Math.PI * 2 / 256); return Math.Cos(a) * x + Math.Sin(a) * y; }
  double Noise(double x, double y) {
    int X = (int)Math.Floor(x), Y = (int)Math.Floor(y); x -= X; y -= Y; X &= 255; Y &= 255; double u = Fade(x), v = Fade(y);
    double a = Grad(P[P[X] + Y], x, y), b = Grad(P[P[X + 1 & 255] + Y], x - 1, y), c = Grad(P[P[X] + (Y + 1 & 255)], x, y - 1), d = Grad(P[P[X + 1 & 255] + (Y + 1 & 255)], x - 1, y - 1);
    return (a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v) * 1.4;
  }
  double Fbm(double x, double y, int octaves) { double s = 0, a = 0.5; for (int i = 0; i < octaves; i++) { s += a * Noise(x, y); double t = 0.8 * x - 0.6 * y; y = (0.6 * x + 0.8 * y) * 2.03 + 11.3; x = t * 2.03 + 5.7; a *= 0.5; } return s; }

  // ---- uneven background light. minimum = light left in the darkest areas, groundKeep = the same for the ground.
  // pools, 6 values each: x, y, radius x, radius y, angle in degrees, strength 0..1. power below 1 softens a second pass over haze.
  public void Light(double minimum, double groundKeep, double[] pools, double power) {
    Parallel.For(0, H, y => {
      var rnd = new Random(y * 7919 + 13); double v = (double)y / H;
      for (int x = 0; x < W; x++) {
        int o = y * Stride + x * 3; double keep = K[o] / 255.0; if (keep >= 1) continue; double u = (double)x / H, dark = 1;
        for (int i = 0; i + 5 < pools.Length; i += 6) { double t = pools[i + 4] * Math.PI / 180, dx = u - pools[i], dy = v - pools[i + 1], p = (dx * Math.Cos(t) + dy * Math.Sin(t)) / pools[i + 2], q = (-dx * Math.Sin(t) + dy * Math.Cos(t)) / pools[i + 3]; dark *= 1 - Math.Min(1, pools[i + 5] * Math.Exp(-(p * p + q * q))); }
        double level = Math.Min(1.08, minimum + (1.08 - minimum) * (1 - dark)), f = Smooth(-0.02, 0.04, v - GroundY(u)), ground = groundKeep + (1 - groundKeep) * Math.Min(1, level);
        level = Math.Pow(level * (1 - f) + ground * f, power); double m = level + (1 - level) * keep, g = (rnd.NextDouble() - .5) * (1 - keep);
        for (int c = 0; c < 3; c++) A[o + c] = Clip(A[o + c] * m + g);
      }
    });
  }

  static void Blur(double[] a, int w, int h, double sigma) {
    int R = Math.Max(1, (int)(sigma * 3)); var g = new double[R + 1]; for (int i = 0; i <= R; i++) g[i] = Math.Exp(-i * i / (2 * sigma * sigma)); var t = new double[a.Length];
    for (int p = 0; p < 2; p++) { bool across = p == 0; var s = across ? a : t; var d = across ? t : a; Parallel.For(0, h, y => { for (int x = 0; x < w; x++) { double v = 0, n = 0; for (int i = -R; i <= R; i++) { int X = across ? x + i : x, Y = across ? y : y + i; if (X < 0 || Y < 0 || X >= w || Y >= h) continue; double q = g[Math.Abs(i)]; v += q * s[Y * w + X]; n += q; } d[y * w + x] = v / n; } }); }
  }
  static double Get(double[] a, int w, int h, double x, double y) { x = Math.Max(0, Math.Min(w - 1.001, x)); y = Math.Max(0, Math.Min(h - 1.001, y)); int i = (int)x, j = (int)y; x -= i; y -= j; int n = j * w + i; return (a[n] * (1 - x) + a[n + 1] * x) * (1 - y) + (a[n + w] * (1 - x) + a[n + w + 1] * x) * y; }

  // ---- haze that takes its color from the light already on the background.
  // amount = even mist, wisps = visible drifting structure, ground = low layer on the floor, dim = darkens the backdrop behind it (0..1).
  // top and bottom (or null) = two heights between which the haze fades in or out. color = null for automatic, else r,g,b.
  public void Haze(double amount, double wisps, double ground, double dim, double[] top, double[] bottom, double[] color, int seed) {
    Seed(seed); int c = Math.Max(4, (int)Math.Round(H / 240.0)), cw = W / c, ch = H / c; var scene = new double[3][]; for (int z = 0; z < 3; z++) scene[z] = new double[cw * ch]; var weight = new double[cw * ch];
    for (int y = 0; y < ch; y++) for (int x = 0; x < cw; x++) { int o = (y * c + c / 2) * Stride + (x * c + c / 2) * 3; double k = 1 - K[o] / 255.0; if ((y * c + c / 2.0) / H > GroundY((x * c + c / 2.0) / H) - 0.01) k = 0; weight[y * cw + x] = k + 1e-6; for (int z = 0; z < 3; z++) scene[z][y * cw + x] = A[o + z] * (k + 1e-6); }
    double sigma = 0.085 * ch; Blur(weight, cw, ch, sigma); for (int z = 0; z < 3; z++) { Blur(scene[z], cw, ch, sigma); for (int i = 0; i < weight.Length; i++) scene[z][i] /= weight[i]; }
    int s = Math.Max(1, (int)Math.Round(H / 1290.0)), w = W / s + 2, h = H / s + 2; double sc = (double)s / H; var depth = new double[w * h]; var fog = new double[3][]; for (int z = 0; z < 3; z++) fog[z] = new double[w * h];
    Parallel.For(0, h, j => { for (int i = 0; i < w; i++) {
      double x = i * sc, y = j * sc, edge = GroundY(x), g = y - edge; int n = j * w + i;
      double q1 = Fbm(x * 1.6, y * 1.6, 2), q2 = Fbm(x * 1.6 + 5.2, y * 1.6 + 1.3, 2), u = x + 0.12 * q1, v = y + 0.12 * q2, big = Fbm(u * 2.1 + 3.3, v * 2.5 + 7.1, 2), mid = Fbm(u * 6.0 + 1.9, v * 6.6 + 4.2, 3);
      double cloud = 0.5 + Smooth(0.20, 1.70, 0.90 + 1.9 * big + 0.45 * mid), wide = 0.45 + 0.5 * big;
      double d1 = 0.94 * x + 0.34 * y + 0.18 * q1, d2 = -0.34 * x + 0.94 * y + 0.18 * q2, z1 = Fbm(d1 * 2.2 + 21, d2 * 3.4 + 6, 4), z2 = Fbm(d1 * 2.2 + 4, d2 * 3.4 + 15, 4), veil = Smooth(-0.16, 0.52, Fbm(d1 * 1.5 + 0.75 * z1 + 2, d2 * 3.1 + 0.75 * z2 + 9, 7) + 0.30 * big);
      double tau = amount * (0.13 + 0.13 * wide) * cloud + wisps * veil * (0.40 + 0.45 * wide);
      if (Ground != null) {
        // The low layer runs on through the ground line, so the haze settles instead of stopping in the air.
        double below = Math.Max(0, g), per = 1 / Math.Sqrt(0.10 + 0.9 * below), low = ground * 0.26 * (0.10 + 1.70 * Smooth(-0.25, 0.45, Fbm(x * 2.6 + 0.3 * q1 + 31, below * 8 * per + 17, 3) + 0.35 * Fbm(x * 5 + 12, below * 12 * per + 3, 2)));
        if (g < 0) tau = tau * (1 - 0.30 * Smooth(-0.22, 0, g)) + low * Math.Exp(g / 0.085);
        else { double end = 1 - Smooth(0.17, 0.31, g); tau = 0.70 * tau * Math.Exp(-g / 0.05) * end + low * Math.Exp(-g / Math.Max(0.05, 0.105 + 0.16 * Fbm(x * 2.6 + 44, 5, 2))) * end; }
      }
      tau = 0.80 * (1 - Math.Exp(-tau / 0.80)); if (top != null) tau *= Smooth(top[0], top[1], y); if (bottom != null) tau *= 1 - Smooth(bottom[0], bottom[1], y); depth[n] = tau;
      var f = new double[3]; double max = 1; for (int z = 0; z < 3; z++) { f[z] = Get(scene[z], cw, ch, x * H / c, Math.Min(y, edge - 0.02) * H / c); max = Math.Max(max, f[z]); }
      // Haze is lit by the scene: the same hue, brighter and paler, and dark where the scene is dark.
      double lit = 0.30 + 0.70 * Smooth(8, 110, max), goal = lit * (150 + 40 * big), pale = 0.22 + 0.25 * veil;
      for (int z = 0; z < 3; z++) { double t = color == null ? f[z] / max * goal : color[2 - z] * lit; fog[z][n] = Math.Min(235, 0.35 * f[z] * 1.6 + 0.65 * (t + (goal - t) * (color == null ? pale : 0))); }
    } });
    Parallel.For(0, H, y => { var rnd = new Random(seed * 131 + y * 7);
      for (int x = 0; x < W; x++) {
        int o = y * Stride + x * 3; double free = 1 - K[o] / 255.0; if (free <= 0) continue; double fx = (double)x / s, fy = (double)y / s, tau = Get(depth, w, h, fx, fy); if (tau < 0.0008) continue;
        double yy = (double)y / H, limit = 1; if (top != null) limit *= Smooth(top[0], top[1], yy); if (bottom != null) limit *= 1 - Smooth(bottom[0], bottom[1], yy);
        double through = Math.Exp(-tau), behind = 1 - dim * limit * (1 - Smooth(-0.10, 0, yy - GroundY((double)x / H))), grain = (rnd.NextDouble() + rnd.NextDouble() + rnd.NextDouble() - 1.5) * 2.2 * (1 - through);
        for (int z = 0; z < 3; z++) { double v0 = A[o + z], v = v0 * behind * through + Get(fog[z], w, h, fx, fy) * (1 - through) + grain; A[o + z] = Clip(v0 + (v - v0) * free); }
      } });
  }

  // ---- light beams, 9 values each: x, y of the lamp (may be outside the photo), angle (0 = straight down, + = to the right),
  // half spread in degrees, length, strength, r, g, b. The light is added in linear light, so it stays soft like real beams in haze.
  public void Beams(double[] b, int seed) {
    int n = b.Length / 9; Seed(seed); var color = new double[n, 3]; for (int i = 0; i < n; i++) for (int c = 0; c < 3; c++) color[i, c] = Lin(b[i * 9 + 6 + c]); var lin = new double[256]; for (int i = 0; i < 256; i++) lin[i] = Lin(i);
    Parallel.For(0, H, y => { var rnd = new Random(y * 9176 + seed); double v = (double)y / H;
      for (int x = 0; x < W; x++) {
        int o = y * Stride + x * 3; double free = 1 - K[o] / 255.0; if (free <= 0) continue; double u = (double)x / H, R = 0, G = 0, B = 0, drift = 1 + 0.35 * Fbm(u * 3.1, v * 2.3, 2);
        for (int i = 0; i < n; i++) {
          int k = i * 9; double t = b[k + 2] * Math.PI / 180, dx = u - b[k], dy = v - b[k + 1], len = dx * Math.Sin(t) + dy * Math.Cos(t); if (len <= 0) continue;
          double side = Math.Abs(dx * Math.Cos(t) - dy * Math.Sin(t)) / (0.012 + len * Math.Tan(b[k + 3] * Math.PI / 180));
          double shape = (0.62 * Math.Exp(-Math.Pow(side / 0.95, 2.6)) + 0.38 * Math.Exp(-Math.Pow(side / 0.45, 2))) * drift + 0.10 * Math.Exp(-Math.Pow(side / 2.1, 2));
          double I = b[k + 5] * shape * Math.Pow(0.075 / (0.075 + len * 0.55), 0.62) * Math.Exp(-Math.Pow(len / b[k + 4], 1.7)); R += I * color[i, 0]; G += I * color[i, 1]; B += I * color[i, 2];
        }
        double f = Smooth(-0.16, 0.08, v - GroundY(u)), lum = (A[o] + A[o + 1] + A[o + 2]) / 3.0, q = 1 - f * (1 - Math.Min(0.35, 0.03 + lum / 160)); R *= q; G *= q; B *= q; double sum = 0.3 * R + 0.4 * G + 0.3 * B; if (sum < 0.0002) continue;
        double hide = 1 / (1 + 1.1 * sum), grain = (rnd.NextDouble() + rnd.NextDouble() - 1) * 1.3; double[] add = { B, G, R };
        for (int c = 0; c < 3; c++) { double l = lin[A[o + c]] * hide + add[c]; if (l > 0.55) l = 0.55 + 0.45 * (1 - Math.Exp(-(l - 0.55) / 0.45)); A[o + c] = Clip(A[o + c] * (1 - free) + free * Math.Max(0, Math.Min(255, Srgb(l) + grain))); }
      } });
  }
}
