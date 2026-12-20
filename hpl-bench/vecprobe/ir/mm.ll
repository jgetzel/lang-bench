declare void @oob() noreturn cold
define void @mm_ir(ptr noalias nocapture %c, ptr noalias nocapture readonly %b, double %aik, i64 %n, i64 %sc, i64 %sb) {
entry:
  %e = icmp eq i64 %n, 0
  br i1 %e, label %exit, label %loop
loop:
  %j = phi i64 [ 0, %entry ], [ %j1, %loop ]
  %pc = getelementptr inbounds nuw double, ptr %c, i64 %j
  %pb = getelementptr inbounds nuw double, ptr %b, i64 %j
  %x = load double, ptr %pc, align 8
  %y = load double, ptr %pb, align 8
  %m = fmul double %aik, %y
  %s = fadd double %x, %m
  store double %s, ptr %pc, align 8
  %j1 = add nuw nsw i64 %j, 1
  %d = icmp eq i64 %j1, %n
  br i1 %d, label %exit, label %loop
exit:
  ret void
}
define void @mm_ir_bc(ptr noalias nocapture %c, ptr noalias nocapture readonly %b, double %aik, i64 %n, i64 %sc, i64 %sb) {
entry:
  %e = icmp eq i64 %n, 0
  br i1 %e, label %exit, label %loop
loop:
  %j = phi i64 [ 0, %entry ], [ %j1, %cont2 ]
  %o1 = icmp uge i64 %j, %sc
  br i1 %o1, label %bad, label %cont1, !prof !0
cont1:
  %o2 = icmp uge i64 %j, %sb
  br i1 %o2, label %bad, label %cont2, !prof !0
cont2:
  %pc = getelementptr inbounds nuw double, ptr %c, i64 %j
  %pb = getelementptr inbounds nuw double, ptr %b, i64 %j
  %x = load double, ptr %pc, align 8
  %y = load double, ptr %pb, align 8
  %m = fmul double %aik, %y
  %s = fadd double %x, %m
  store double %s, ptr %pc, align 8
  %j1 = add nuw nsw i64 %j, 1
  %d = icmp eq i64 %j1, %n
  br i1 %d, label %exit, label %loop
bad:
  call void @oob()
  unreachable
exit:
  ret void
}
!0 = !{!"branch_weights", i32 1, i32 2000}
