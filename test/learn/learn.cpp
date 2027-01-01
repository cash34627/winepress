// Learns the upscaler's filters from photographs, by least squares, and compares them with
// plain enlarging on pictures it has not seen. See learn.sh.
#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <filesystem>
#include <mutex>
#include <random>
#include <string>
#include <thread>
#include <vector>
#pragma GCC diagnostic ignored "-Wunused-result"
using namespace std;
typedef float F;
struct P {
  int w = 0, h = 0;
  vector<F> p;
  F at(int x, int y) const { return p[clamp(y, 0, h - 1) * w + clamp(x, 0, w - 1)]; }
};
P load(string n) {
  P o;
  FILE *f = fopen(n.c_str(), "rb");
  fscanf(f, "P5 %d %d 255", &o.w, &o.h);
  fgetc(f);
  vector<unsigned char> t(o.w * o.h);
  fread(t.data(), 1, t.size(), f);
  fclose(f);
  o.p.resize(t.size());
  for (size_t i = 0; i < t.size(); i++)
    o.p[i] = t[i] / 255.f;
  return o;
}
P turn(const P &a, int k) {
  P o;
  bool t = k & 1;
  o.w = t ? a.h : a.w;
  o.h = t ? a.w : a.h;
  o.p.resize(a.p.size());
  for (int y = 0; y < o.h; y++)
    for (int x = 0; x < o.w; x++) {
      int u = t ? y : x, v = t ? x : y;
      if (k & 2)
        u = a.w - 1 - u;
      if (k & 4)
        v = a.h - 1 - v;
      o.p[y * o.w + x] = a.p[v * a.w + u];
    }
  return o;
}
// The mean over what each of the smaller picture's pixels covers, as a game that smooths its edges draws it.
P shrink(const P &a, int w, int h) {
  auto one = [](int n, int m) {
    vector<vector<pair<int, F>>> r(m);
    double s = (double)n / m;
    for (int i = 0; i < m; i++) {
      double l = i * s, e = l + s;
      for (int j = (int)l; j < n && j < e; j++) {
        double c = min<double>(j + 1, e) - max<double>(j, l);
        if (c > 1e-6)
          r[i].push_back({j, (F)(c / s)});
      }
    }
    return r;
  };
  auto X = one(a.w, w), Y = one(a.h, h);
  P t;
  t.w = w;
  t.h = a.h;
  t.p.assign(w * a.h, 0);
  for (int y = 0; y < a.h; y++)
    for (int x = 0; x < w; x++) {
      F s = 0;
      for (auto &q : X[x])
        s += a.p[y * a.w + q.first] * q.second;
      t.p[y * w + x] = s;
    }
  P o;
  o.w = w;
  o.h = h;
  o.p.assign(w * h, 0);
  for (int y = 0; y < h; y++)
    for (auto &q : Y[y])
      for (int x = 0; x < w; x++)
        o.p[y * w + x] += t.p[q.first * w + x] * q.second;
  for (auto &v : o.p)
    v = roundf(v * 255) / 255;
  return o;
}
constexpr int A = 12, ST = 4, CO = 3, H = A * ST * CO;
#ifndef R
#define R 4
#endif
constexpr int T = R * R, B = 9, N = T * B;
int hashof(const P &a, int x, int y) {
  F p = 0, q = 0, r = 0;
  for (int j = -1; j < 1; j++)
    for (int i = -1; i < 1; i++) {
      F A_ = a.at(x + i, y + j), B_ = a.at(x + i + 1, y + j), C_ = a.at(x + i, y + j + 1),
        D_ = a.at(x + i + 1, y + j + 1), gx = (B_ + D_ - A_ - C_) * .5f, gy = (C_ + D_ - A_ - B_) * .5f;
      p += gx * gx;
      q += gx * gy;
      r += gy * gy;
    }
  F tr = (p + r) * .5f, d = sqrtf((p - r) * (p - r) * .25f + q * q), l1 = tr + d, l2 = max(tr - d, 0.f);
  F an = atan2f(2 * q, p - r) * .5f;
  if (an < 0)
    an += M_PI;
  int ia = min(A - 1, (int)(an / M_PI * A));
  F s = sqrtf(l1), t = sqrtf(l2), c = (s - t) / (s + t + 1e-5f);
  int is = s < .012f ? 0 : s < .035f ? 1 : s < .1f ? 2 : 3, ic = c < .25f ? 0 : c < .5f ? 1 : 2;
  return (ia * ST + is) * CO + ic;
}
inline void basis(F u, F v, F *b) {
  b[0] = 1;
  b[1] = u;
  b[2] = v;
  b[3] = u * v;
  b[4] = u * u;
  b[5] = v * v;
  b[6] = u * u * v;
  b[7] = u * v * v;
  b[8] = u * u * v * v;
}
inline F taps(const P &a, F ax, F ay, F *t, F &u, F &v) {
  int ox = floorf(ax), oy = floorf(ay);
  u = ax - ox;
  v = ay - oy;
  F m = (a.at(ox, oy) * (1 - u) + a.at(ox + 1, oy) * u) * (1 - v) +
        (a.at(ox, oy + 1) * (1 - u) + a.at(ox + 1, oy + 1) * u) * v;
  int k = 0;
  for (int j = 0; j < R; j++)
    for (int i = 0; i < R; i++)
      t[k++] = a.at(ox + i - (R / 2 - 1), oy + j - (R / 2 - 1)) - m;
  u -= .5f;
  v -= .5f;
  return m;
}
vector<float> W(H *N, 0);
F mine(const P &a, F ax, F ay, int h) {
  F t[T], b[B], u, v;
  F m = taps(a, ax, ay, t, u, v);
  basis(u, v, b);
  F s = m;
  const F *w = &W[h * N];
  for (int k = 0; k < T; k++) {
    F c = 0;
    for (int i = 0; i < B; i++)
      c += w[k * B + i] * b[i];
    s += c * t[k];
  }
  return s;
}
F cubic(const P &a, F ax, F ay) {
  int ox = floorf(ax), oy = floorf(ay);
  F u = ax - ox, v = ay - oy;
  auto w = [](F t, F *o) {
    o[0] = ((-.5f * t + 1) * t - .5f) * t;
    o[1] = (1.5f * t - 2.5f) * t * t + 1;
    o[2] = ((-1.5f * t + 2) * t + .5f) * t;
    o[3] = (.5f * t - .5f) * t * t;
  };
  F x[4], y[4];
  w(u, x);
  w(v, y);
  F s = 0;
  for (int j = 0; j < 4; j++)
    for (int i = 0; i < 4; i++)
      s += x[i] * y[j] * a.at(ox - 1 + i, oy - 1 + j);
  return s;
}
template <class G> void each(int n, G g) {
  atomic<int> k{0};
  vector<thread> t;
  for (int i = 0; i < 4; i++)
    t.emplace_back([&, i] {
      for (int j; (j = k++) < n;)
        g(j, i);
    });
  for (auto &x : t)
    x.join();
}
bool solve(vector<double> &M, vector<double> &b, int n) {
  for (int i = 0; i < n; i++) {
    for (int k = 0; k < i; k++) {
      double f = M[i * n + k];
      for (int j = k; j < 0; j++)
        ;
      M[i * n + i] -= f * f;
    }
    double d = M[i * n + i];
    if (d <= 0)
      return false;
    d = sqrt(d);
    M[i * n + i] = d;
    for (int r = i + 1; r < n; r++) {
      double s = M[r * n + i];
      for (int k = 0; k < i; k++)
        s -= M[r * n + k] * M[i * n + k];
      M[r * n + i] = s / d;
    }
  }
  for (int i = 0; i < n; i++) {
    double s = b[i];
    for (int k = 0; k < i; k++)
      s -= M[i * n + k] * b[k];
    b[i] = s / M[i * n + i];
  }
  for (int i = n - 1; i >= 0; i--) {
    double s = b[i];
    for (int k = i + 1; k < n; k++)
      s -= M[k * n + i] * b[k];
    b[i] = s / M[i * n + i];
  }
  return true;
}
double SHARP = 0;
int SOFT = 0, NOISY = 0;
F NOISE = .012f;
void soften(P &a) {
  for (int k = 0; k < 2; k++) {
    P o = a;
    for (int y = 0; y < a.h; y++)
      for (int x = 0; x < a.w; x++)
        o.p[y * a.w + x] = .76f * a.at(x, y) +
                           .12f * (k ? a.at(x - 1, y) + a.at(x + 1, y) : a.at(x, y - 1) + a.at(x, y + 1));
    a = o;
  }
}
double crisp(const P &a) {
  double s = 0;
  for (int y = 0; y < a.h; y++)
    for (int x = 1; x < a.w; x++)
      s += fabsf(a.p[y * a.w + x] - a.p[y * a.w + x - 1]);
  return s;
}
int main(int c, char **v) {
  vector<string> tr, te;
  for (auto &e : filesystem::directory_iterator("g")) {
    string n = e.path().stem();
    if (n[0] == 'p' || (n[0] == 'u' && n.size() == 4 && stoi(n.substr(1)) > 70))
      te.push_back(n);
    else
      tr.push_back(n);
  }
  sort(tr.begin(), tr.end());
  sort(te.begin(), te.end());
  if (c > 1)
    SHARP = atof(v[1]);
  if (getenv("SOFT"))
    SOFT = atoi(getenv("SOFT"));
  if (getenv("NOISY"))
    NOISY = atoi(getenv("NOISY"));
  const bool tsoft = getenv("TSOFT"), tnoise = getenv("TNOISE");
  const double ratios[] = {2, 1.5, 1.25, 1.7143, 1.3333};
  if (c > 2 && !strcmp(v[2], "use")) {
    FILE *f = fopen("w.bin", "rb");
    fread(W.data(), 4, W.size(), f);
    fclose(f);
  } else {
    vector<vector<double>> M(4, vector<double>(H * (size_t)N * N, 0)), Bv(4, vector<double>(H * N, 0));
    vector<vector<long>> cnt(4, vector<long>(H, 0));
    each(tr.size() * 3, [&](int j, int id) {
      mt19937 r(j);
      P hi = turn(load("g/" + tr[j / 3] + ".pgm"), r() % 8);
      double q = ratios[j % 3 == 0 ? 0 : j % 5];
      int w = hi.w / q, h = hi.h / q;
      P lo = shrink(hi, w, h);
      if (r() % 100 < SOFT)
        soften(lo);
      if (r() % 100 < NOISY)
        for (auto &p : lo.p)
          p += ((int)(r() % 1024) - 512) / 512.f * NOISE;
      double sx = (double)w / hi.w, sy = (double)h / hi.h;
      vector<unsigned short> hs(w * h);
      for (int y = 0; y < h; y++)
        for (int x = 0; x < w; x++)
          hs[y * w + x] = hashof(lo, x, y);
      int n = 60000;
      for (int k = 0; k < n; k++) {
        int x = r() % hi.w, y = r() % hi.h;
        F ax = (x + .5) * sx - .5, ay = (y + .5) * sy - .5;
        int hh = hs[min(h - 1, (int)((y + .5) * sy)) * w + min(w - 1, (int)((x + .5) * sx))];
        F t[T], b[B], u, vv;
        F m = taps(lo, ax, ay, t, u, vv);
        basis(u, vv, b);
        F f[N];
        for (int a = 0; a < T; a++)
          for (int i = 0; i < B; i++)
            f[a * B + i] = t[a] * b[i];
        F y0 = hi.at(x, y);
        if (SHARP > 0) {
          F bl = (hi.at(x - 1, y) + hi.at(x + 1, y) + hi.at(x, y - 1) + hi.at(x, y + 1)) * .25f;
          y0 += SHARP * (y0 - bl);
        }
        y0 -= m;
        double *mm = &M[id][hh * (size_t)N * N];
        for (int a = 0; a < N; a++) {
          F fa = f[a];
          double *row = mm + a * N;
          for (int d = 0; d <= a; d++)
            row[d] += fa * f[d];
        }
        double *bb = &Bv[id][hh * N];
        for (int a = 0; a < N; a++)
          bb[a] += f[a] * y0;
        cnt[id][hh]++;
      }
    });
    for (int i = 1; i < 4; i++) {
      for (size_t k = 0; k < M[0].size(); k++)
        M[0][k] += M[i][k];
      for (size_t k = 0; k < Bv[0].size(); k++)
        Bv[0][k] += Bv[i][k];
      for (int k = 0; k < H; k++)
        cnt[0][k] += cnt[i][k];
    }
    // First one for all, towards which the rest lean where there is little to learn from.
    vector<double> G(N * N, 0), g(N, 0);
    for (int h = 0; h < H; h++) {
      for (int k = 0; k < N * N; k++)
        G[k] += M[0][h * (size_t)N * N + k];
      for (int k = 0; k < N; k++)
        g[k] += Bv[0][h * N + k];
    }
    double tg = 0;
    for (int i = 0; i < N; i++)
      tg += G[i * N + i];
    for (int i = 0; i < N; i++)
      G[i * N + i] += tg / N * 1e-5;
    auto G2 = G;
    solve(G2, g, N);
    each(H, [&](int h, int) {
      vector<double> m(N * N), b(N);
      double t = 0;
      for (int k = 0; k < N * N; k++)
        m[k] = M[0][h * (size_t)N * N + k];
      for (int i = 0; i < N; i++)
        t += m[i * N + i];
      double lam = t / N * 2e-4 + 1e-3;
      for (int i = 0; i < N; i++) {
        b[i] = Bv[0][h * N + i] + lam * g[i];
        m[i * N + i] += lam;
      }
      if (!solve(m, b, N))
        b = g;
      for (int i = 0; i < N; i++)
        W[h * N + i] = b[i];
    });
    FILE *f = fopen("w.bin", "wb");
    fwrite(W.data(), 4, W.size(), f);
    fclose(f);
  }
  double sum[5][6] = {};
  int n[5] = {};
  vector<string> line(te.size() * 3);
  each(te.size() * 3, [&](int j, int) {
    string nm = te[j / 3];
    P hi = load("g/" + nm + ".pgm");
    double q = ratios[j % 3];
    int w = hi.w / q, h = hi.h / q;
    P lo = shrink(hi, w, h);
    if (tsoft)
      soften(lo);
    if (tnoise) {
      mt19937 r(j);
      for (auto &p : lo.p)
        p += ((int)(r() % 1024) - 512) / 512.f * NOISE;
    }
    P made[3] = {hi, hi, hi};
    double sx = (double)w / hi.w, sy = (double)h / hi.h, e[3] = {};
    for (int y = 0; y < hi.h; y++)
      for (int x = 0; x < hi.w; x++) {
        F ax = (x + .5) * sx - .5, ay = (y + .5) * sy - .5, t[T], u, vv;
        F m = taps(lo, ax, ay, t, u, vv),
          o[3] = {m, cubic(lo, ax, ay),
                  mine(lo, ax, ay,
                       hashof(lo, min(w - 1, (int)((x + .5) * sx)), min(h - 1, (int)((y + .5) * sy))))};
        for (int k = 0; k < 3; k++) {
          F g = clamp(o[k], 0.f, 1.f);
          made[k].p[y * hi.w + x] = g;
          F d = g - hi.at(x, y);
          e[k] += d * d;
        }
      }
    char b[200];
    snprintf(b, 200, "%-6s x%.2f", nm.c_str(), q);
    line[j] = b;
    double c0 = crisp(hi), cr[3];
    for (int k = 0; k < 3; k++)
      cr[k] = crisp(made[k]) / c0;
    static mutex mu;
    lock_guard<mutex> g(mu);
    int grp = (nm[0] == 'p' ? 3 : 0);
    if (grp == 3 && j % 3 == 2)
      grp = -1;
    else if (grp == 3)
      grp = 3 + j % 3;
    else
      grp = j % 3;
    for (int k = 0; k < 3; k++) {
      double d = 10 * log10(hi.p.size() / e[k]);
      snprintf(b, 200, "  %.2f", d);
      line[j] += b;
      if (grp >= 0) {
        sum[grp][k] += d;
        sum[grp][3 + k] += 100 * cr[k];
      }
    }
    if (grp >= 0)
      n[grp]++;
  });
  const char *nm[] = {"city photos x2", "city photos x1.5", "city photos x1.25", "drawn street x2",
                      "drawn street x1.5"};
  puts("                     bilinear  cubic  learned");
  for (int i = 0; i < 5; i++)
    if (n[i])
      printf("%-20s %6.2f  %6.2f  %6.2f    crisp %3.0f %3.0f %3.0f %%\n", nm[i], sum[i][0] / n[i],
             sum[i][1] / n[i], sum[i][2] / n[i], sum[i][3] / n[i], sum[i][4] / n[i], sum[i][5] / n[i]);
}
