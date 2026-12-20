# Third-party notices

Programs in this repository were copied or adapted from the projects below. Each copied file keeps its own header. SOURCES.md lists every file with its source and what was changed.

## The Computer Language Benchmarks Game

Source: https://salsa.debian.org/benchmarksgame-team/benchmarksgame.git (programs from benchmarksgame-sourcecode.zip), commit 40296663ed350d5fe4a6ab5e367bab61cb77c219. License text from https://benchmarksgame-team.pages.debian.net/benchmarksgame/license.html.

Derived files (copied unchanged, or ported from these entries):

- nbody/{c,go,cs}, nbody/{rust,haskell}
- spectralnorm/{c,go,cs}, spectralnorm/{rust,haskell}
- mandelbrot/{c,go,cs}, mandelbrot/{rust,haskell}
- fannkuchredux/{c,go,cs}, fannkuchredux/{rust,haskell}
- binarytrees/{c,go,haskell}, binarytrees/{rust,cs}
- the Lean ports of the above

Revised BSD license

This is a specific instance of the Open Source Initiative (OSI) BSD license template.

Copyright © 2004-2008 Brent Fulgham, 2005-2025 Isaac Gouy

All rights reserved.

Redistribution and use in source and binary forms, with or without modification, are permitted provided that the following conditions are met:

1. Redistributions of source code must retain the above copyright notice, this list of conditions and the following disclaimer.

2. Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the following disclaimer in the documentation and/or other materials provided with the distribution.

3. Neither the name "The Computer Language Benchmarks Game" nor the name "The Benchmarks Game" nor the name "The Computer Language Shootout Benchmarks" nor the names of its contributors may be used to endorse or promote products derived from this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT OWNER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

## kostya/benchmarks

Source: https://github.com/kostya/benchmarks, commit 5bc68b3705fddd0fdb16b8748c4f2c73e1032a43.

Derived files: bf/bench.b (unchanged). The bf and json programs follow the design of its brainfuck and json tasks; their other sources were written for this repository.

Copyright (c) 2014 'Konstantin Makarchev'

MIT License

Permission is hereby granted, free of charge, to any person obtaining
a copy of this software and associated documentation files (the
"Software"), to deal in the Software without restriction, including
without limitation the rights to use, copy, modify, merge, publish,
distribute, sublicense, and/or sell copies of the Software, and to
permit persons to whom the Software is furnished to do so, subject to
the following conditions:

The above copyright notice and this permission notice shall be
included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE
LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION
OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION
WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

## Other notices

- test/bench programs from koka-lang/koka (rbtree, deriv, nqueens, cfold; Haskell, Lean and C++ originals) are Apache-2.0; the copied files keep their headers.
- hpl-bench/community/src/Batteries and hpl-bench/community/src/Parser carry their own Apache-2.0 LICENSE files.
