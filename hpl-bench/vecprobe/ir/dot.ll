; IR side. @dot_ir: reassoc on the reduction, noalias, nuw/nsw index, no checks.
; @dot_ir_bc: same with the two bounds checks (early exit through a noreturn call).
; @dot_ir_bc_deref: same plus llvm.assume "dereferenceable" operand bundles (byte size = size*8, dynamic).
declare void @oob() noreturn cold
declare void @llvm.assume(i1)

define double @dot_ir(ptr noalias nocapture readonly %a, ptr noalias nocapture readonly %p, i64 %n, i64 %sa, i64 %sp) {
entry:
  %e = icmp eq i64 %n, 0
  br i1 %e, label %exit, label %loop
loop:
  %i = phi i64 [ 0, %entry ], [ %i1, %loop ]
  %s = phi double [ 0.0, %entry ], [ %s1, %loop ]
  %pa = getelementptr inbounds nuw double, ptr %a, i64 %i
  %pp = getelementptr inbounds nuw double, ptr %p, i64 %i
  %x = load double, ptr %pa, align 8
  %y = load double, ptr %pp, align 8
  %m = fmul reassoc double %x, %y
  %s1 = fadd reassoc double %s, %m
  %i1 = add nuw nsw i64 %i, 1
  %d = icmp eq i64 %i1, %n
  br i1 %d, label %exit, label %loop
exit:
  %r = phi double [ 0.0, %entry ], [ %s1, %loop ]
  ret double %r
}

define double @dot_ir_bc(ptr noalias nocapture readonly %a, ptr noalias nocapture readonly %p, i64 %n, i64 %sa, i64 %sp) {
entry:
  %e = icmp eq i64 %n, 0
  br i1 %e, label %exit, label %loop
loop:
  %i = phi i64 [ 0, %entry ], [ %i1, %cont2 ]
  %s = phi double [ 0.0, %entry ], [ %s1, %cont2 ]
  %o1 = icmp uge i64 %i, %sa
  br i1 %o1, label %bad, label %cont1, !prof !0
cont1:
  %o2 = icmp uge i64 %i, %sp
  br i1 %o2, label %bad, label %cont2, !prof !0
cont2:
  %pa = getelementptr inbounds nuw double, ptr %a, i64 %i
  %pp = getelementptr inbounds nuw double, ptr %p, i64 %i
  %x = load double, ptr %pa, align 8
  %y = load double, ptr %pp, align 8
  %m = fmul reassoc double %x, %y
  %s1 = fadd reassoc double %s, %m
  %i1 = add nuw nsw i64 %i, 1
  %d = icmp eq i64 %i1, %n
  br i1 %d, label %exit, label %loop
bad:
  call void @oob()
  unreachable
exit:
  %r = phi double [ 0.0, %entry ], [ %s1, %cont2 ]
  ret double %r
}

define double @dot_ir_bc_deref(ptr noalias nocapture readonly %a, ptr noalias nocapture readonly %p, i64 %n, i64 %sa, i64 %sp) {
entry:
  %ba = shl nuw i64 %sa, 3
  %bp = shl nuw i64 %sp, 3
  call void @llvm.assume(i1 true) [ "dereferenceable"(ptr %a, i64 %ba), "dereferenceable"(ptr %p, i64 %bp) ]
  %e = icmp eq i64 %n, 0
  br i1 %e, label %exit, label %loop
loop:
  %i = phi i64 [ 0, %entry ], [ %i1, %cont2 ]
  %s = phi double [ 0.0, %entry ], [ %s1, %cont2 ]
  %o1 = icmp uge i64 %i, %sa
  br i1 %o1, label %bad, label %cont1, !prof !0
cont1:
  %o2 = icmp uge i64 %i, %sp
  br i1 %o2, label %bad, label %cont2, !prof !0
cont2:
  %pa = getelementptr inbounds nuw double, ptr %a, i64 %i
  %pp = getelementptr inbounds nuw double, ptr %p, i64 %i
  %x = load double, ptr %pa, align 8
  %y = load double, ptr %pp, align 8
  %m = fmul reassoc double %x, %y
  %s1 = fadd reassoc double %s, %m
  %i1 = add nuw nsw i64 %i, 1
  %d = icmp eq i64 %i1, %n
  br i1 %d, label %exit, label %loop
bad:
  call void @oob()
  unreachable
exit:
  %r = phi double [ 0.0, %entry ], [ %s1, %cont2 ]
  ret double %r
}
!0 = !{!"branch_weights", i32 1, i32 2000}
