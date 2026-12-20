-- JSON parse and query: build the text of N coordinate records, parse it with a recursive-descent parser into a tree, then
-- sum the coordinates, the name lengths and the node count. Same grammar, data and output as ../c/main.c, on strict
-- ByteStrings with Either for errors; arrays and objects are lists, and a string is cut out in runs between escapes.
{-# LANGUAGE BangPatterns, OverloadedStrings #-}
import qualified Data.ByteString.Builder as BB
import qualified Data.ByteString.Char8 as B
import qualified Data.ByteString.Lazy as BL
import Data.Bits
import Data.Char
import Data.List (foldl')
import Data.Word
import System.Environment
import System.Exit
import System.IO

data Json = JNull | JBool !Bool | JNum !Int | JStr !B.ByteString | JArr [Json] | JObj [(B.ByteString, Json)]

type P a = B.ByteString -> Either String (a, B.ByteString)

skipWs :: B.ByteString -> B.ByteString
skipWs = B.dropWhile (\c -> c == ' ' || c == '\n' || c == '\t' || c == '\r')

failAt :: String -> B.ByteString -> Either String a
failAt msg rest = Left (msg ++ ", " ++ show (B.length rest) ++ " bytes before the end")

keyword :: B.ByteString -> Json -> P Json
keyword kw v s
  | kw `B.isPrefixOf` s = Right (v, B.drop (B.length kw) s)
  | otherwise = failAt "unexpected character" s

number :: P Json
number s = case B.readInt s of
  Just (n, r) -> Right (JNum n, r)
  Nothing -> failAt "expected digits" s

-- after the opening quote
string :: P B.ByteString
string = go []
  where
    go acc s =
      let (plain, r) = B.break (\c -> c == '"' || c == '\\') s
       in case B.uncons r of
            Nothing -> failAt "unterminated string" r
            Just ('"', t) -> Right (B.concat (reverse (plain : acc)), t)
            Just (_, t) -> case B.uncons t of
              Just ('n', u) -> go ("\n" : plain : acc) u
              Just ('t', u) -> go ("\t" : plain : acc) u
              Just ('r', u) -> go ("\r" : plain : acc) u
              Just ('u', u)
                | B.length u >= 4 && B.all isHexDigit (B.take 4 u) ->
                    go (utf8 (B.foldl' (\v d -> v * 16 + digitToInt d) 0 (B.take 4 u)) : plain : acc) (B.drop 4 u)
              Just (c, u) | c == '"' || c == '\\' || c == '/' -> go (B.singleton c : plain : acc) u
              _ -> failAt "bad escape" t
    utf8 = BL.toStrict . BB.toLazyByteString . BB.charUtf8 . chr

array :: [Json] -> P Json
array acc s0 = case B.uncons s of
  Just (']', t) -> Right (JArr (reverse acc), t)
  _ -> do
    (v, r0) <- value s
    let r = skipWs r0
    case B.uncons r of
      Just (',', t) -> array (v : acc) t
      Just (']', t) -> Right (JArr (reverse (v : acc)), t)
      _ -> failAt "expected ',' or ']'" r
  where s = skipWs s0

object :: [(B.ByteString, Json)] -> P Json
object acc s0 = case B.uncons s of
  Just ('}', t) -> Right (JObj (reverse acc), t)
  Just ('"', t) -> do
    (k, r0) <- string t
    case B.uncons (skipWs r0) of
      Just (':', r1) -> do
        (v, r2) <- value r1
        let r = skipWs r2
        case B.uncons r of
          Just (',', u) -> object ((k, v) : acc) u
          Just ('}', u) -> Right (JObj (reverse ((k, v) : acc)), u)
          _ -> failAt "expected ',' or '}'" r
      _ -> failAt "unexpected character" r0
  _ -> failAt "unexpected character" s
  where s = skipWs s0

value :: P Json
value s0 = case B.uncons s of
  Nothing -> failAt "unexpected end of input" s
  Just (c, t)
    | c == 'n' -> keyword "null" JNull s
    | c == 't' -> keyword "true" (JBool True) s
    | c == 'f' -> keyword "false" (JBool False) s
    | c == '"' -> do (str, r) <- string t; return (JStr str, r)
    | c == '[' -> array [] t
    | c == '{' -> object [] t
    | c == '-' || isDigit c -> number s
    | otherwise -> failAt "unexpected character" s
  where s = skipWs s0

parse :: B.ByteString -> Either String Json
parse s = do
  (v, r) <- value s
  if B.null (skipWs r) then Right v else failAt "trailing input" r

get :: B.ByteString -> Json -> Either String Json
get key (JObj kvs) | Just v <- lookup key kvs = Right v
get key _ = Left ("no key " ++ B.unpack key)

count :: Json -> Int
count (JArr xs) = foldl' (\n x -> n + count x) 1 xs
count (JObj kvs) = foldl' (\n (_, x) -> n + count x) 1 kvs
count _ = 1

generate :: Int -> B.ByteString
generate n = BL.toStrict (BB.toLazyByteString ("{\"coordinates\":[" <> go 0 42 <> "\n], \"info\": \"some info\"}"))
  where
    next :: Word64 -> Word64
    next s = s * 6364136223846793005 + 1442695040888963407
    coord s = BB.intDec (fromIntegral (s `shiftR` 33) `mod` 200000 - 100000)
    go :: Int -> Word64 -> BB.Builder
    go i s
      | i == n = mempty
      | otherwise =
          let s1 = next s; s2 = next s1; s3 = next s2; s4 = next s3
           in (if i > 0 then "," else "") <> "\n  {\"x\": " <> coord s1 <> ", \"y\": " <> coord s2 <> ", \"z\": " <> coord s3
                <> ", \"name\": \"n" <> BB.intDec (fromIntegral (s4 `shiftR` 33) `mod` 1000)
                <> "\\t\\\"q\\\"\", \"opts\": {\"1\": [1, true, null]}}" <> go (i + 1) s4

run :: Int -> Either String String
run n = do
  root <- parse (generate n)
  coords <- get "coordinates" root
  cs <- case coords of JArr cs -> Right cs; _ -> Left "coordinates is not an array"
  let step (!sx, !sy, !sz, !names) c = do
        x <- get "x" c; y <- get "y" c; z <- get "z" c; name <- get "name" c
        case (x, y, z, name) of
          (JNum a, JNum b, JNum d, JStr s) -> Right (sx + a, sy + b, sz + d, names + B.length s)
          _ -> Left "bad record"
      sumAll !acc [] = Right acc
      sumAll !acc (c : rest) = step acc c >>= \acc' -> sumAll acc' rest
  (sx, sy, sz, names) <- sumAll (0, 0, 0, 0) cs
  return (unwords (map show [n, sx, sy, sz, names, count root]))

main :: IO ()
main = do
  n <- (\as -> if null as then 1000 else read (head as)) <$> getArgs
  case run n of
    Right line -> putStrLn line
    Left e -> hPutStrLn stderr ("error: " ++ e) >> exitWith (ExitFailure 1)
