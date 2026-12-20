/* board: the search of ../lean/Main.lean (spec) in plain C: the board is a struct of nine bytes passed by value, a move
   writes a copy. Same order of cells, same scores. */
#include <stdio.h>
#include <stdlib.h>

enum { E, X, O };
typedef struct { unsigned char c[9]; } board;

static int wins(board b, int c) {
  const unsigned char *s = b.c;
  return (s[0] == c && s[1] == c && s[2] == c) || (s[3] == c && s[4] == c && s[5] == c) ||
         (s[6] == c && s[7] == c && s[8] == c) || (s[0] == c && s[3] == c && s[6] == c) ||
         (s[1] == c && s[4] == c && s[7] == c) || (s[2] == c && s[5] == c && s[8] == c) ||
         (s[0] == c && s[4] == c && s[8] == c) || (s[2] == c && s[4] == c && s[6] == c);
}

typedef struct { long score; long n; } result;

static result search(board b, int turn, int free) {
  if (free == 0) return (result){0, 1};
  if (wins(b, X)) return (result){1, 1};
  if (wins(b, O)) return (result){-1, 1};
  long best = turn == X ? -2 : 2, n = 1;
  for (int i = 0; i < 9; i++) {
    if (b.c[i] == E) {
      board nb = b; nb.c[i] = turn;
      result r = search(nb, turn == X ? O : X, free - 1);
      best = turn == X ? (r.score > best ? r.score : best) : (r.score < best ? r.score : best);
      n += r.n;
    }
  }
  return (result){best, n};
}

int main(int argc, char **argv) {
  long n = argc > 1 ? atol(argv[1]) : 9;
  long score = 0, visited = 0;
  for (long r = 0; r < n; r++) {
    board b = {{0}}; b.c[r % 9] = X;
    result s = search(b, O, 8);
    score += s.score; visited += s.n;
  }
  printf("%ld %ld\n", score, visited);
  return 0;
}
