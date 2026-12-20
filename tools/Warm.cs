// The cs jit-warm build: calls the program's Main 5 times in one process and prints "warm_ms=<median of runs 3 to 5>" to stderr.
// Runs 1 and 2 are the warm-up (README, Fairness). Reflection, so this file is not part of the jit and aot builds.
using System; using System.Diagnostics; using System.Linq; using System.Reflection;
static class Warm {
  static void Main(string[] args) {
    var flags = BindingFlags.Static | BindingFlags.Public | BindingFlags.NonPublic;
    var main = Assembly.GetExecutingAssembly().GetTypes().Where(t => t != typeof(Warm)).Select(t => t.GetMethod("Main", flags)).First(m => m != null);
    var ms = new double[5];
    for (int i = 0; i < 5; i++) {
      var sw = Stopwatch.StartNew();
      main.Invoke(null, main.GetParameters().Length == 0 ? null : new object[] { args });
      ms[i] = sw.Elapsed.TotalMilliseconds;
    }
    Console.Out.Flush();
    Console.Error.WriteLine($"warm_ms={ms.Skip(2).OrderBy(x => x).ElementAt(1):F2}");
  }
}
