use std::alloc::{GlobalAlloc, Layout};
use std::sync::atomic::{AtomicU64, Ordering::Relaxed};
extern "C" {
    fn mi_malloc_aligned(size: usize, align: usize) -> *mut u8;
    fn mi_zalloc_aligned(size: usize, align: usize) -> *mut u8;
    fn mi_realloc_aligned(p: *mut u8, size: usize, align: usize) -> *mut u8;
    fn mi_free(p: *mut u8);
}
pub struct Count;
#[inline(always)] fn bump(n: usize) { if cfg!(count) { ALLOCS.fetch_add(1, Relaxed); BYTES.fetch_add(n as u64, Relaxed); } }
pub static ALLOCS: AtomicU64 = AtomicU64::new(0);
pub static BYTES: AtomicU64 = AtomicU64::new(0);
unsafe impl GlobalAlloc for Count {
    unsafe fn alloc(&self, l: Layout) -> *mut u8 { bump(l.size()); unsafe { mi_malloc_aligned(l.size(), l.align()) } }
    unsafe fn alloc_zeroed(&self, l: Layout) -> *mut u8 { bump(l.size()); unsafe { mi_zalloc_aligned(l.size(), l.align()) } }
    unsafe fn realloc(&self, p: *mut u8, l: Layout, n: usize) -> *mut u8 { bump(n); unsafe { mi_realloc_aligned(p, n, l.align()) } }
    unsafe fn dealloc(&self, p: *mut u8, _l: Layout) { unsafe { mi_free(p) } }
}
pub fn report() { eprintln!("share-count allocs={} bytes={}", ALLOCS.load(Relaxed), BYTES.load(Relaxed)); }
