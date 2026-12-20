unsafe def rdU (a : FloatArray) (i : USize) : Float := a.uget i lcProof
unsafe def wrU (a : FloatArray) (i : USize) (v : Float) : FloatArray := a.uset i v lcProof
unsafe def rdAU (a : Array UInt32) (i : USize) : UInt32 := a.uget i lcProof
unsafe def wrAU (a : Array UInt32) (i : USize) (v : UInt32) : Array UInt32 := a.uset i v lcProof
unsafe def rdBU (a : ByteArray) (i : USize) : UInt8 := a.uget i lcProof
@[inline, implemented_by rdU] def rd (a : FloatArray) (i : USize) : Float :=
  if h : i.toNat < a.size then a.uget i h else 0.0
@[inline, implemented_by wrU] def wr (a : FloatArray) (i : USize) (v : Float) : FloatArray :=
  if h : i.toNat < a.size then a.uset i v h else a
@[inline, implemented_by rdAU] def rdA (a : Array UInt32) (i : USize) : UInt32 :=
  if h : i.toNat < a.size then a.uget i h else 0
@[inline, implemented_by wrAU] def wrA (a : Array UInt32) (i : USize) (v : UInt32) : Array UInt32 :=
  if h : i.toNat < a.size then a.uset i v h else a
@[inline, implemented_by rdBU] def rdB (a : ByteArray) (i : USize) : UInt8 :=
  if h : i.toNat < a.size then a.uget i h else 0
