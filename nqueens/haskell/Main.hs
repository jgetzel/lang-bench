-- From Koka's test/bench/haskell/nqueens.hs; changed: the board size is the argument (was 13), and type
-- signatures (Int): without them the numbers default to Integer and the run allocates 14.8 GB instead of 0.3 GB. See SOURCES.md.
import System.Environment
data List a = Nil | Cons !a !(List a)

len :: List a -> Int
len xs
  = len' xs 0

len' :: List a -> Int -> Int
len' xs acc
  = case xs of
      Nil -> acc
      Cons _ t -> len' t $! (acc+1)

safe :: Int -> Int -> List Int -> Bool
safe queen diag xs
  = case xs of
      Nil      -> True
      Cons q t -> queen /= q && queen /= q + diag && queen /= q - diag && safe queen (diag + 1) t

appendSafe :: Int -> List Int -> List (List Int) -> List (List Int)
appendSafe k soln solns
  = if (k <= 0)
     then solns
     else if safe k 1 soln
           then appendSafe (k-1) soln (Cons (Cons k soln) solns)
           else appendSafe (k-1) soln solns


extend :: Int -> List (List Int) -> List (List Int) -> List (List Int)
extend n acc solns
  = case solns of
      Nil            -> acc
      Cons soln rest -> extend n (appendSafe n soln acc) rest

find_solutions :: Int -> Int -> List (List Int)
find_solutions n k
  = if k == 0
     then Cons Nil Nil
     else extend n Nil (find_solutions n (k-1))

-- fst_solution n = head (find_solutions n n)

queens :: Int -> Int
queens n
  = len (find_solutions n n)

main
  = do n <- (\as -> if null as then 13 else read (head as)) <$> getArgs
       print (queens n)
