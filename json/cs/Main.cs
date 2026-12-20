// JSON parse and query: build the text of N coordinate records, parse it with a recursive-descent parser into a tree, then
// sum the coordinates, the name lengths and the node count. Same parser and data as ../c/main.c; errors are exceptions.
using System;
using System.Collections.Generic;
using System.Text;

abstract class Json { }
sealed class JNull : Json { }
sealed class JBool : Json { public readonly bool B; public JBool(bool b) { B = b; } }
sealed class JNum : Json { public readonly long N; public JNum(long n) { N = n; } }
sealed class JStr : Json { public readonly string S; public JStr(string s) { S = s; } }
sealed class JArr : Json { public readonly List<Json> Items = new(); }
sealed class JObj : Json { public readonly List<KeyValuePair<string, Json>> Items = new(); }

sealed class Parser {
  readonly string input;
  int pos;
  Parser(string input) { this.input = input; }

  int Peek() => pos < input.Length ? input[pos] : -1;
  FormatException Fail(string msg) => new FormatException($"{msg} at offset {pos}");

  void SkipWs() {
    for (int c; (c = Peek()) == ' ' || c == '\n' || c == '\t' || c == '\r';) pos++;
  }

  void Expect(char c) {
    if (Peek() != c) throw Fail("unexpected character");
    pos++;
  }

  Json Keyword(string kw, Json v) {
    foreach (char c in kw) Expect(c);
    return v;
  }

  char Hex4() {
    int v = 0;
    for (int i = 0; i < 4; i++) {
      int c = Peek();
      if (c < 0 || !Uri.IsHexDigit((char)c)) throw Fail("bad hex digit");
      v = v * 16 + Convert.ToInt32(((char)c).ToString(), 16);
      pos++;
    }
    return (char)v;
  }

  string String() {
    Expect('"');
    var acc = new StringBuilder();
    for (;;) {
      int c = Peek();
      if (c < 0) throw Fail("unterminated string");
      pos++;
      if (c == '"') return acc.ToString();
      if (c != '\\') { acc.Append((char)c); continue; }
      int e = Peek();
      pos++;
      switch (e) {
        case 'n': acc.Append('\n'); break;
        case 't': acc.Append('\t'); break;
        case 'r': acc.Append('\r'); break;
        case '"': case '\\': case '/': acc.Append((char)e); break;
        case 'u': acc.Append(Hex4()); break;
        default: throw Fail("bad escape");
      }
    }
  }

  Json Number() {
    bool neg = Peek() == '-';
    if (neg) pos++;
    long v = 0;
    int n = 0;
    for (int c; (c = Peek()) >= '0' && c <= '9'; n++) { v = v * 10 + (c - '0'); pos++; }
    if (n == 0) throw Fail("expected digits");
    return new JNum(neg ? -v : v);
  }

  Json Array() {
    var a = new JArr();
    for (;;) {
      SkipWs();
      if (Peek() == ']') { pos++; return a; }
      a.Items.Add(Value());
      SkipWs();
      if (Peek() == ',') pos++;
      else if (Peek() != ']') throw Fail("expected ',' or ']'");
    }
  }

  Json Object() {
    var o = new JObj();
    for (;;) {
      SkipWs();
      if (Peek() == '}') { pos++; return o; }
      string k = String();
      SkipWs();
      Expect(':');
      o.Items.Add(new KeyValuePair<string, Json>(k, Value()));
      SkipWs();
      if (Peek() == ',') pos++;
      else if (Peek() != '}') throw Fail("expected ',' or '}'");
    }
  }

  Json Value() {
    SkipWs();
    int c = Peek();
    switch (c) {
      case -1: throw Fail("unexpected end of input");
      case 'n': return Keyword("null", new JNull());
      case 't': return Keyword("true", new JBool(true));
      case 'f': return Keyword("false", new JBool(false));
      case '"': return new JStr(String());
      case '[': pos++; return Array();
      case '{': pos++; return Object();
      default:
        if (c == '-' || (c >= '0' && c <= '9')) return Number();
        throw Fail("unexpected character");
    }
  }

  public static Json Parse(string s) {
    var p = new Parser(s);
    Json v = p.Value();
    p.SkipWs();
    if (p.Peek() >= 0) throw p.Fail("trailing input");
    return v;
  }
}

static class Program {
  static Json Get(Json j, string key) {
    if (j is JObj o)
      foreach (var kv in o.Items)
        if (kv.Key == key) return kv.Value;
    throw new KeyNotFoundException($"no key {key}");
  }

  static long Count(Json j) {
    long n = 1;
    if (j is JArr a) foreach (var x in a.Items) n += Count(x);
    if (j is JObj o) foreach (var kv in o.Items) n += Count(kv.Value);
    return n;
  }

  static string Generate(int n) {
    ulong rng = 42;
    long Next() { rng = unchecked(rng * 6364136223846793005UL + 1442695040888963407UL); return (long)(rng >> 33); }
    var s = new StringBuilder("{\"coordinates\":[");
    for (int i = 0; i < n; i++) {
      long x = Next() % 200000 - 100000, y = Next() % 200000 - 100000, z = Next() % 200000 - 100000, k = Next() % 1000;
      if (i > 0) s.Append(',');
      s.Append($"\n  {{\"x\": {x}, \"y\": {y}, \"z\": {z}, \"name\": \"n{k}\\t\\\"q\\\"\", \"opts\": {{\"1\": [1, true, null]}}}}");
    }
    return s.Append("\n], \"info\": \"some info\"}").ToString();
  }

  static int Main(string[] args) {
    int n = args.Length > 0 ? int.Parse(args[0]) : 1000;
    try {
      Json root = Parser.Parse(Generate(n));
      long sx = 0, sy = 0, sz = 0, names = 0;
      foreach (Json c in ((JArr)Get(root, "coordinates")).Items) {
        sx += ((JNum)Get(c, "x")).N;
        sy += ((JNum)Get(c, "y")).N;
        sz += ((JNum)Get(c, "z")).N;
        names += ((JStr)Get(c, "name")).S.Length;
      }
      Console.WriteLine($"{n} {sx} {sy} {sz} {names} {Count(root)}");
      return 0;
    } catch (Exception e) when (e is FormatException || e is KeyNotFoundException || e is InvalidCastException) {
      Console.Error.WriteLine($"error: {e.Message}");
      return 1;
    }
  }
}
