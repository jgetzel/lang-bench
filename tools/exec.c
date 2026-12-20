// exec CMD...: measure.py starts programs through this, so the child's peak resident set is not the Python parent's (fork copies it).
#include <unistd.h>
int main(int argc, char **argv) { (void)argc; execvp(argv[1], argv + 1); return 127; }
