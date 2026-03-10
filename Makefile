#
# Make file for simple scanner and parser
#

# flags and defs for built-in compiler rules
CFLAGS = -I. -Wall -Wno-unused-function -g
CC = gcc

# default rule, build the parser into a 'jc' executable
all: jc

# yacc "-d" flag creates y.tab.h header
# yacc opts: -d -t -v
y.tab.c: parser.y
	yacc -d parser.y

# lex rule includes y.tab.c to force yacc to run first
# lex "-d" flag turns on debugging output, if you want it
# lex opts: -d -T
lex.yy.c: scanner.l y.tab.c
	lex scanner.l

# jc executable needs scanner and parser object files
jc: lex.yy.o y.tab.o symtable.o astree.o
	$(CC) -o $@ $? $(CFLAGS)

# test run of the program using file input redirection
test: jc
	./jc test.j > test.s
	$(CC) -o test test.s
	./test
	./jc test.j

memcheck: jc
	valgrind --leak-check=full --show-leak-kinds=all --track-origins=yes ./jc test.j

# clean the directory for a pure rebuild (do "make clean")
clean: 
	rm -f lex.yy.c y.tab.c y.tab.h *.o *.s jc test
