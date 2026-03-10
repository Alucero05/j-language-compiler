/****
* Lex scanner for simple example
* - see the header comments in parser.y for more 
*   explanation of what this scanner does
****/

/****** Header definitions ******/
%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
// The ifndef below allows this scanner definition to be
// used either with a yacc generated parser or all by
// itself (if LEXONLY is defined)
#ifndef LEXONLY
// definitions are auto-created by yacc so just include them
#include "y.tab.h"
extern int debug; // declared and set in parser.y
#else
// we must have explicit definitions for standalone mode
typedef union { int ival; char* str; } yystype;
#define YYSTYPE yystype
yystype yylval;
#define KWPROGRAM 1
#define KWFUNCTION 2
#define KWCALL 3
#define KWGLOBAL 4
#define KWLOCAL 5
#define KWINT 6
#define KWSTRING 7
#define KWWHILE 8
#define KWDO 9
#define KWIF 10
#define KWTHEN 11
#define KWELSE 12
#define KWRETURNVAL 13
#define LBRACE 14
#define RBRACE 15
#define LPAREN 16
#define RPAREN 17
#define LBRACKET 18
#define RBRACKET 19
#define SEMICOLON 20
#define COMMA 21
#define EQUALS 22
#define RELOP 23
#define ADDOP 24
#define ID 25
#define STRING 26
#define NUMBER 27
int debug=1;
#endif
%}

/* This option is useful for printing out a syntax error
*  message and printing out the line # it occurred on
*/
%option yylineno

/****** Token Patterns ******/
%%
[ \t\n\r]+ { /* skipping white space */ }

"program"  	{ if (debug) printf("lex: KWPROGRAM\n"); return KWPROGRAM; }
"function" 	{ if (debug) printf("lex: KWFUNCTION\n"); return KWFUNCTION; }
"call"     	{ if (debug) printf("lex: KWCALL\n"); return KWCALL; }
"global"   	{ if (debug) printf("lex: KWGLOBAL\n"); return KWGLOBAL; }
"local"        { if (debug) printf("lex: KWLOCAL\n"); return KWLOCAL; }
"int"      	{ if (debug) printf("lex: KWINT\n"); return KWINT; }
"string"   	{ if (debug) printf("lex: KWSTRING\n"); return KWSTRING; }
"while"    	{ if (debug) printf("lex: KWWHILE\n"); return KWWHILE; }
"do"       	{ if (debug) printf("lex: KWDO\n"); return KWDO; }
"if"       	{ if (debug) printf("lex: KWIF\n"); return KWIF; }
"then"     	{ if (debug) printf("lex: KWTHEN\n"); return KWTHEN; }
"else"     	{ if (debug) printf("lex: KWELSE\n"); return KWELSE; }
"returnvalue"   { if (debug) printf("lex: KWRETURNVAL\n"); return KWRETURNVAL; }

"=="       { if (debug) printf("lex: RELOP (==)\n"); yylval.ival='='; return RELOP; }
"!="       { if (debug) printf("lex: RELOP (!=)\n"); yylval.ival='!'; return RELOP; }
"<"        { if (debug) printf("lex: RELOP (<)\n"); yylval.ival='<'; return RELOP; }
">"        { if (debug) printf("lex: RELOP (>)\n"); yylval.ival='>'; return RELOP; }

"{"        { if (debug) printf("lex: LBRACE\n"); return LBRACE; }
"}"        { if (debug) printf("lex: RBRACE\n"); return RBRACE; }
"("        { if (debug) printf("lex: LPAREN\n"); return LPAREN; }
")"        { if (debug) printf("lex: RPAREN\n"); return RPAREN; }
"["        { if (debug) printf("lex: LBRACKET\n"); return LBRACKET; }
"]"        { if (debug) printf("lex: RBRACKET\n"); return RBRACKET; }
";"        { if (debug) printf("lex: SEMICOLON\n"); return SEMICOLON; }
","	   { if (debug) printf("lex: COMMA\n"); return COMMA; }
"="        { if (debug) printf("lex: EQUALS\n"); return EQUALS; }

"+"        { if (debug) printf("lex: ADDOP (+)\n"); yylval.ival='+'; return ADDOP; }
"-"        { if (debug) printf("lex: ADDOP (-)\n"); yylval.ival='-'; return ADDOP; }

[a-zA-Z_][a-zA-Z0-9_]* {
    if (debug) printf("lex: ID (%s)\n", yytext);
    yylval.str = strdup(yytext);
    return(ID);
}

\"([^\\\"]|\\.)*\" {
    if (debug) printf("lex: STRING (%s)\n", yytext);
    yylval.str = strdup(yytext);
    return(STRING);
}

[0-9]+ {
    if (debug) printf("lex: NUMBER (%s)\n", yytext);
    yylval.ival = strtol(yytext, NULL, 10);
    return(NUMBER);
}

. {
    fprintf(stderr, "Unexpected character %c\n", yytext[0]);
}

%%
/****** Functions (not used when used with parser) *******/

//
// Code in the ifdef block below is only for compiling the
// scanner all by itself, for testing purposes. The 
// Makefile shows how to compile it under the "ltest" rule
// (do "make ltest" to build it)
//
#ifdef LEXONLY

// A main for standalone testing (uses just stdin as input)
int main(int argc, char **argv) 
{
   do {
      yylex();
   } while (1);
   // while (!feof(stdin)); doesn't work if redirecting a file
   // in because the file is read in and buffered, and eof is
   // true too early, causing lex to stop; rather, use while(1)
   // and then do a hard exit in yywrap(); ugly, but works!
   return 0;
}

int yywrap()
{
   exit(0); // hard exit!
   //return(1);
}

#endif // LEXONLY
