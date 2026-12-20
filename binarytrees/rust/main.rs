// binary-trees. Transliterated from the Benchmarks Game's plain C program binarytrees.gcc (../c/main.c): one allocation per node,
// freed when the tree is dropped. The Game's Rust entries are parallel or use an arena crate.
struct Tree { left: Option<Box<Tree>>, right: Option<Box<Tree>> }

fn item_check(t: &Tree) -> i64 {
    match (&t.left, &t.right) {
        (Some(l), Some(r)) => 1 + item_check(l) + item_check(r),
        _ => 1,
    }
}

fn bottom_up_tree(depth: u32) -> Box<Tree> {
    if depth > 0 {
        Box::new(Tree { left: Some(bottom_up_tree(depth - 1)), right: Some(bottom_up_tree(depth - 1)) })
    } else {
        Box::new(Tree { left: None, right: None })
    }
}

fn main() {
    let n: u32 = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(10);
    let min_depth = 4;
    let max_depth = if min_depth + 2 > n { min_depth + 2 } else { n };
    let stretch_depth = max_depth + 1;
    println!("stretch tree of depth {}\t check: {}", stretch_depth, item_check(&bottom_up_tree(stretch_depth)));
    let long_lived_tree = bottom_up_tree(max_depth);
    let mut depth = min_depth;
    while depth <= max_depth {
        let iterations = 1i64 << (max_depth - depth + min_depth);
        let mut check = 0;
        for _ in 0..iterations {
            check += item_check(&bottom_up_tree(depth));
        }
        println!("{}\t trees of depth {}\t check: {}", iterations, depth, check);
        depth += 2;
    }
    println!("long lived tree of depth {}\t check: {}", max_depth, item_check(&long_lived_tree));
}
