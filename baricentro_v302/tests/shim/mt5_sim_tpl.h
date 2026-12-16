// mt5_sim_tpl.h — definizioni dei template dell'API MQL5 per il runtime simulato (tests/sim).
// Incluso da mt5_full.h solo con -DMT5_SIM. Le funzioni non template sono in tests/sim/mt5_sim.cpp.
#pragma once
#include <string>
#include <vector>
#include <cstdio>

//--- conversioni per Print/Comment/FileWrite/StringFormat
struct SimArg { int kind; long long i; double d; std::string s; };   // kind 0 intero, 1 double, 2 stringa
inline SimArg SimA(const string &v) { return SimArg{2, 0, 0.0, v.raw()}; }
inline SimArg SimA(double v) { return SimArg{1, 0, v, ""}; }
inline SimArg SimA(float v) { return SimArg{1, 0, (double)v, ""}; }
inline SimArg SimA(bool v) { return SimArg{2, 0, 0.0, v ? "true" : "false"}; }
template<class T> inline SimArg SimA(const T &v) { return SimArg{0, (long long)v, 0.0, ""}; }
std::string SimArgText(const SimArg &a);
std::string SimFormat(const std::string &fmt, const std::vector<SimArg> &args);
void        SimPrintText(const std::string &s);
void        SimCommentText(const std::string &s);
uint        SimFileWriteFields(int h, const std::vector<std::string> &fields);
uint        SimFileReadBytes(int h, std::vector<uchar> &out, int count);
uint        SimFileWriteBytes(int h, const uchar *p, int n);

template<class... A> std::vector<SimArg> SimArgs(const A &... a) { return std::vector<SimArg>{SimA(a)...}; }

template<class... A> void Print(const A &... a)
  { std::string s; for(auto &x : SimArgs(a...)) s += SimArgText(x); SimPrintText(s); }
template<class... A> void Alert(const A &... a) { Print(a...); }
template<class... A> void PrintFormat(const string &f, const A &... a) { SimPrintText(SimFormat(f.raw(), SimArgs(a...))); }
template<class... A> void Comment(const A &... a)
  { std::string s; for(auto &x : SimArgs(a...)) s += SimArgText(x); SimCommentText(s); }
template<class... A> string StringFormat(const string &f, const A &... a) { return string::from(SimFormat(f.raw(), SimArgs(a...))); }
template<class... A> uint FileWrite(int h, const A &... a)
  { std::vector<std::string> v; for(auto &x : SimArgs(a...)) v.push_back(SimArgText(x)); return SimFileWriteFields(h, v); }
template<class E> string EnumToString(E e) { return string::from(std::to_string((long long)e)); }

//--- array
template<class T> int  ArraySize(const MArr<T> &a) { return (int)a.size(); }
template<class T, unsigned long N> int ArraySize(const T (&)[N]) { return (int)N; }
template<class T> int  ArrayResize(MArr<T> &a, int n, int) { if(n < 0) return -1; a.resize((size_t)n); return n; }
template<class T> bool ArrayRemove(MArr<T> &a, uint start, uint count)
  {
   if(start >= a.size()) return false;
   size_t e = (count == (uint)WHOLE_ARRAY) ? a.size() : std::min(a.size(), (size_t)start + count);
   a.erase(a.begin() + start, a.begin() + (long)e);
   return true;
  }
template<class T> bool ArraySetAsSeries(MArr<T> &, bool flag) { return !flag; }
template<class T> void ArrayFree(MArr<T> &a) { a.clear(); }
template<class T> void ZeroMemory(T &x) { x = T(); }

//--- stringhe <-> array
template<class A> int StringToCharArray(const string &s, A &arr, int start, int count, uint)
  {
   const std::string &r = s.raw();
   size_t n = r.size() + 1;                    // terminatore incluso, come MQL5
   if(count >= 0 && (size_t)count < n) n = (size_t)count;
   if(arr.size() < (size_t)start + n) arr.resize((size_t)start + n);
   for(size_t i = 0; i < n; i++) arr[(size_t)start + i] = (i < r.size()) ? (uchar)r[i] : 0;
   return (int)n;
  }
inline void SimSplit(const std::string &s, char sep, std::vector<std::string> &out)
  {
   out.clear();
   if(s.empty()) return;
   std::string cur;
   for(char c : s) { if(c == sep) { out.push_back(cur); cur.clear(); } else cur += c; }
   out.push_back(cur);
  }
template<class T> int StringSplit(const string &s, ushort sep, MArr<T> &out)
  {
   std::vector<std::string> p; SimSplit(s.raw(), (char)sep, p);
   out.resize(p.size());
   for(size_t i = 0; i < p.size(); i++) out[i] = string::from(p[i]);
   return (int)p.size();
  }
template<unsigned long N> int StringSplit(const string &s, ushort sep, string (&out)[N])
  {
   std::vector<std::string> p; SimSplit(s.raw(), (char)sep, p);
   if(p.size() > N) return -1;
   for(size_t i = 0; i < p.size(); i++) out[i] = string::from(p[i]);
   return (int)p.size();
  }

//--- file binari
template<class A> uint FileReadArray(int h, A &arr, int start, int count)
  {
   std::vector<uchar> b; uint n = SimFileReadBytes(h, b, count);
   if(arr.size() < (size_t)start + n) arr.resize((size_t)start + n);
   for(uint i = 0; i < n; i++) arr[(size_t)start + i] = b[i];
   return n;
  }
template<class A> uint FileWriteArray(int h, const A &arr, int start, int count)
  {
   int n = (count == WHOLE_ARRAY) ? (int)arr.size() - start : count;
   if(n <= 0) return 0;
   return SimFileWriteBytes(h, &arr[(size_t)start], n);
  }
