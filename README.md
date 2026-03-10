# J Language Compiler

A compiler for a small C-like programming language called **J**, built using **Lex** and **Yacc**. This project parses source code, builds an abstract syntax tree (AST), manages symbols with a symbol table, and generates **x86-64 assembly code**.

## Features

- Lexical analysis with Lex
- Parsing with Yacc
- Abstract syntax tree construction
- Symbol table management
- x86-64 assembly generation
- Support for:
  - variables
  - functions
  - conditionals
  - loops
  - arrays

## Files

- `scanner.l` - lexical analyzer
- `parser.y` - grammar and parser rules
- `astree.c`, `astree.h` - AST construction and code generation
- `symtable.c`, `symtable.h` - symbol table implementation
- `test.j` - sample input program
- `Makefile` - build instructions

## Build

```bash
make
