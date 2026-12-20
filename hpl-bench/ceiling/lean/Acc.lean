@[inline] def rd (a : FloatArray) (i : USize) : Float :=
  if h : i.toNat < a.size then a.uget i h else 0.0
@[inline] def wr (a : FloatArray) (i : USize) (v : Float) : FloatArray :=
  if h : i.toNat < a.size then a.uset i v h else a
@[inline] def rdA (a : Array UInt32) (i : USize) : UInt32 :=
  if h : i.toNat < a.size then a.uget i h else 0
@[inline] def wrA (a : Array UInt32) (i : USize) (v : UInt32) : Array UInt32 :=
  if h : i.toNat < a.size then a.uset i v h else a
@[inline] def rdB (a : ByteArray) (i : USize) : UInt8 :=
  if h : i.toNat < a.size then a.uget i h else 0
