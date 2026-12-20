// Brainfuck interpreter: parse the program file into a tree of operations, run it on a growing tape of ints, print the
// checksum of what it printed. The design of kostya/benchmarks brainfuck/bf.cs (its quiet mode), without its start/stop
// notification over a socket and its self-test.
using System;
using System.Collections.Generic;
using System.IO;

enum OpT { Inc, Move, Loop, Print }

readonly struct Op {
  public readonly OpT Type; public readonly int Val; public readonly Op[] Loop;
  public Op(OpT type, int val, Op[] loop = null) { Type = type; Val = val; Loop = loop; }
}

sealed class Machine {
  int[] tape = new int[1];
  int pos, sum1, sum2;
  public int Checksum => (sum2 << 8) | sum1;

  public static Op[] Parse(byte[] code, ref int i) {
    var ops = new List<Op>();
    while (i < code.Length) {
      switch ((char)code[i++]) {
        case '+': ops.Add(new Op(OpT.Inc, 1)); break;
        case '-': ops.Add(new Op(OpT.Inc, -1)); break;
        case '>': ops.Add(new Op(OpT.Move, 1)); break;
        case '<': ops.Add(new Op(OpT.Move, -1)); break;
        case '.': ops.Add(new Op(OpT.Print, 0)); break;
        case '[': ops.Add(new Op(OpT.Loop, 0, Parse(code, ref i))); break;
        case ']': return ops.ToArray();
      }
    }
    return ops.ToArray();
  }

  public void Eval(Op[] ops) {
    foreach (var op in ops) {
      switch (op.Type) {
        case OpT.Inc: tape[pos] += op.Val; break;
        case OpT.Move:
          pos += op.Val;
          if (pos >= tape.Length) Array.Resize(ref tape, tape.Length * 2);
          break;
        case OpT.Loop: while (tape[pos] != 0) Eval(op.Loop); break;
        case OpT.Print:
          sum1 = (sum1 + tape[pos]) % 255;
          sum2 = (sum2 + sum1) % 255;
          break;
      }
    }
  }
}

static class Bf {
  static void Main(string[] args) {
    byte[] code = File.ReadAllBytes(args[0]);
    int i = 0;
    var ops = Machine.Parse(code, ref i);
    var m = new Machine();
    m.Eval(ops);
    Console.WriteLine($"Output checksum: {m.Checksum}");
  }
}
