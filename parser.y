/* parser.y - Yacc parser for J language */

/*
Grammar for this assignment

wholeprogram -> globals functions program
program -> KWPROGRAM LBRACE statements RBRACE
functions -> function functions | empty
function -> KWFUNCTION ID LPAREN parameters RPAREN LBRACE localvars statements RBRACE
statements -> statement statements | empty
statement -> funcall | assignment | ifthenelse | whileloop
funcall -> KWCALL ID LPAREN arguments RPAREN SEMICOLON
assignment -> ID EQUALS expression SEMICOLON | ID LBRACKET expression RBRACKET EQUALS expression SEMICOLON
arguments -> empty | argument | argument COMMA arguments
argument -> expression
expression -> NUMBER | ID | ID LBRACKET expression RBRACKET | STRING | KWRETURNVAL | expression ADDOP expression
globals -> empty | KWGLOBAL vardecl SEMICOLON globals
vardecl -> KWINT ID | KWSTRING ID | KWINT ID LBRACKET NUMBER RBRACKET
parameters -> empty | paramdecl | paramdecl COMMA parameters
paramdecl -> KWINT ID | KWSTRING ID
localvars -> empty | KWLOCAL localdecl SEMICOLON localvars
localdecl -> KWINT ID | KWSTRING ID
ifthenelse -> KWIF LPAREN boolexpr RPAREN KWTHEN LBRACE statements RBRACE KWELSE LBRACE statements RBRACE
whileloop -> KWWHILE LPAREN boolexpr RPAREN KWDO LBRACE statements RBRACE
boolexpr -> expression RELOP expression
*/

%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>
#include "symtable.h"
#include "astree.h"
extern int stringLabelCounter;
extern int yylex_destroy();

#define MAX_STRING 100

// Function prototypes
int yyerror(char *s);
int yylex(void);
int debug = 0;

Symbol** symbolTable;
ASTNode* astRoot;

void freeStrings();
void assignParameterOffsets(ASTNode* paramList);
void assignLocalOffsets(ASTNode* localList);

// Track parameter and local variable counts for functions
int paramCount = 0;
int localVarCount = 0;

void syncSymbolOffsets(ASTNode* node) {
    while (node) {
        if (node->type == AST_VARDECL && node->strval) {
            Symbol* sym = findSymbol(symbolTable, node->strval);
            if (sym) {
                node->offset = sym->offset;
                node->varKind = sym->kind;
                if (debug) fprintf(stderr, "SYNC OFFSET: name=%s kind=%d offset=%d\n",
                                   node->strval, sym->kind, sym->offset);
            }
        }
        node = node->next;
    }
}

%}

/* token value data types */
%union { 	
   int ival;  // for most scanner tokens
   char* str; // tokens that need a string, like ID and STRING
   struct astnode_s * astnode; // for all grammar nonterminals
}

/* Starting non-terminal */
%start wholeprogram
/* All nonterminal actions generate an AST node or subtree */
%type <astnode> program statements statement funcall function functions argument arguments expression 
%type <astnode> globals vardecl localvars localdecl parameters paramdecl assignment whileloop ifthenelse boolexpr returnstmt

/* Token types */
%token <ival> KWPROGRAM KWCALL KWFUNCTION KWGLOBAL KWLOCAL KWINT KWSTRING KWWHILE KWDO KWIF KWTHEN KWELSE KWRETURNVAL 
%token <ival> SEMICOLON LPAREN RPAREN LBRACE RBRACE LBRACKET RBRACKET NUMBER ADDOP RELOP COMMA EQUALS 
%token <str>  ID STRING 

%left ADDOP

%%

wholeprogram: globals functions program
    {
    	if (debug) fprintf(stderr,"Whole Program AST:\n");
	astRoot = (ASTNode*) newASTNode(AST_PROGRAM);
	astRoot->child[0] = $1;
	astRoot->child[1] = $2;
	astRoot->child[2] = $3;
    }

program: KWPROGRAM LBRACE statements RBRACE
    {
	$$ = $3;
    }
	
functions: /*empty*/
    { $$ = NULL; }
  | function functions
    {
    	if (debug) fprintf(stderr,"functions def!\n");
        $1->next = $2;
        $$ = $1;
    }

function: KWFUNCTION ID LPAREN parameters RPAREN LBRACE localvars statements RBRACE
    {
    	if (debug) fprintf(stderr,"function def\n");
        $$ = (ASTNode*) newASTNode(AST_FUNCTION);
        $$->strval = $2;
        $$->strNeedsFreed = 1;
        $$->child[0] = $4;
	$$->child[2] = $7;
        $$->child[1] = $8;

	assignParameterOffsets($4);
	syncSymbolOffsets($4);      // sync parameter list
	assignLocalOffsets($7);
	syncSymbolOffsets($7);      // sync local variable list

	syncSymbolOffsets($8);      // sync all variables used in statements

	delScopeLevel(symbolTable, S_LOCAL);
	paramCount = 0;
	localVarCount = 0;
    }

statements: /*empty*/
    { $$ = NULL; }
  | statement statements
    {
    	if (debug) fprintf(stderr,"Statements\n");
	$1->next = $2;
	$$ = $1;
    }

statement: funcall
    { $$ = $1; }
  | assignment
    { $$ = $1; }
  | ifthenelse
    { $$ = $1; }
  | whileloop
    { $$ = $1; }
  | returnstmt
    { $$ = $1; }

funcall: KWCALL ID LPAREN arguments RPAREN SEMICOLON
    {
    	if (debug) printf("function call to %s!\n", $2);
	$$ = (ASTNode*) newASTNode(AST_FUNCALL);
    	$$->strval = $2;
   	$$->strNeedsFreed = 1;
    	$$->child[0] = $4;
    }

assignment: ID EQUALS expression SEMICOLON
    {
	Symbol* sym = findSymbol(symbolTable, $1);
    	if (!sym) {
            fprintf(stderr, "Error: assignment to undeclared identifier '%s'\n", $1);
            exit(1);
    	}   
	fprintf(stderr, "DEBUG SYMBOL RESOLVE: name=%s kind=%d offset=%d\n", $1, sym->kind, sym->offset); 
	$$ = (ASTNode*) newASTNode(AST_ASSIGNMENT);
    	$$->strval = $1;
   	$$->strNeedsFreed = 1;
   	$$->child[0] = $3;

	$$->ival = sym->kind;
	$$->varKind = sym->kind;

	if (sym->kind == K_PARAM || sym->kind == K_LOCAL) {
	    $$->offset = sym->offset;
	}
    }
  | ID LBRACKET expression RBRACKET EQUALS expression SEMICOLON
    {
	Symbol* sym = findSymbol(symbolTable, $1);
	if (!sym) {
            fprintf(stderr, "Error: assignment to undeclared identifier '%s'\n", $1);
            exit(1);
        }
	if (sym->kind != K_GLOBALARRAY) {
	    fprintf(stderr, "Error: array indexing used on non-array variable '%s'\n", $1);
            exit(1);
	}
	fprintf(stderr, "DEBUG SYMBOL RESOLVE: name=%s kind=%d offset=%d\n", $1, sym->kind, sym->offset);
	$$ = (ASTNode*) newASTNode(AST_ASSIGNMENT);
	$$->strval = $1;
	$$->strNeedsFreed = 1;	
	$$->child[1] = $3;
	$$->child[0] = $6;
	$$->ival = K_GLOBALARRAY;
    	$$->offset = sym->offset;       
	$$->varKind = sym->kind;        
    }

arguments: /*empty*/
    { $$ = NULL; }
  | argument
    {
        $$ = $1;
    }
  | argument COMMA arguments
    {
    	$1->next = $3;
	$$ = $1;
    }

argument: expression
    {
	if (debug) fprintf(stderr,"argument!\n");
    	$$ = (ASTNode*) newASTNode(AST_ARGUMENT);
    	$$->child[0] = $1;
    }

expression: NUMBER
    {
	if (debug) fprintf(stderr,"expression - number %d\n", $1);
    	$$ = (ASTNode*) newASTNode(AST_CONSTANT);
    	$$->ival = $1;
    }
  | ID
    {
	if (debug) fprintf(stderr,"expression - variable %s\n", $1);
    	Symbol* sym = findSymbol(symbolTable, $1);
	if (!sym) {
	    fprintf(stderr, "Error: undeclared identifier '%s'\n", $1);
	    exit(1);
	}
	fprintf(stderr, "DEBUG SYMBOL RESOLVE: name=%s kind=%d offset=%d\n", $1, sym->kind, sym->offset);

	$$ = (ASTNode*) newASTNode(AST_VARREF);
    	$$->strval = $1;
    	$$->strNeedsFreed = 1;
	$$->ival = sym->kind;
	$$->varKind = sym->kind;
	$$->offset = sym->offset;
    }
  | ID LBRACKET expression RBRACKET
    {
    	Symbol* sym = findSymbol(symbolTable, $1);
        if (!sym) {
            fprintf(stderr, "Error: undeclared identifier '%s'\n", $1);
            exit(1);
        }
	if (sym->kind != K_GLOBALARRAY) {
            fprintf(stderr, "Error: array indexing used on non-array variable '%s'\n", $1);
            exit(1);
        }
	fprintf(stderr, "DEBUG SYMBOL RESOLVE: name=%s kind=%d offset=%d\n", $1, sym->kind, sym->offset);

	$$ = (ASTNode*) newASTNode(AST_VARREF);
	$$->strval = $1;
	$$->strNeedsFreed = 1;
	$$->child[0] = $3;
        $$->ival = K_GLOBALARRAY;
	$$->varKind = K_GLOBALARRAY;
	$$->offset = sym->offset;
    }
  | STRING
    {
	if (debug) fprintf(stderr,"expression - string %s\n", $1);
        $$ = (ASTNode*) newASTNode(AST_CONSTANT);
        $$->valType = T_STRING;
        $$->strval = $1;
        $$->strNeedsFreed = 1;
    	$$->label = addString($1);
    }
  | KWRETURNVAL
    {
    	$$ = (ASTNode*) newASTNode(AST_CONSTANT);
    	$$->valType = T_RETURNVAL;
    }
  | expression ADDOP expression
    {
	if (debug) fprintf(stderr,"expression - binary op %c\n", $2);
    	
	if ($1->type == AST_EXPRESSION && $1->ival == $2) {
            // Turn (a + b) + c into a + (b + c)
            ASTNode* newRight = (ASTNode*) newASTNode(AST_EXPRESSION);
            newRight->ival = $2;
            newRight->child[0] = $1->child[1];
            newRight->child[1] = $3;

            $1->child[1] = newRight;
            $$ = $1;
    	} else {
            $$ = (ASTNode*) newASTNode(AST_EXPRESSION);
            $$->ival = $2;
            $$->child[0] = $1;
            $$->child[1] = $3;
    	}
    }

globals: /*empty*/
    { $$ = NULL; }
  | KWGLOBAL vardecl SEMICOLON globals
    {
	if (debug) fprintf(stderr,"globals!\n");
    	$2->next = $4;
    	$$ = $2;
    }

vardecl: KWINT ID
    {
	if (debug) fprintf(stderr,"int declaration %s\n", $2);
    	addSymbol(symbolTable, $2, S_GLOBAL, T_INT, 0, 0, K_GLOBAL);
    	$$ = (ASTNode*) newASTNode(AST_VARDECL);
    	$$->strval = $2;
    	$$->strNeedsFreed = 1;
    	$$->ival = T_INT;
    }
  | KWSTRING ID
    {
	if (debug) fprintf(stderr,"string declaration %s\n", $2);
    	addSymbol(symbolTable, $2, S_GLOBAL, T_STRING, 0, 0, K_GLOBAL);
    	$$ = (ASTNode*) newASTNode(AST_VARDECL);
    	$$->strval = $2;
    	$$->strNeedsFreed = 1;
    	$$->ival = T_STRING;
    }
  | KWINT ID LBRACKET NUMBER RBRACKET
    {
    	if (debug) fprintf(stderr,"int array declaration %s[%d]\n", $2, $4);
        addSymbol(symbolTable, $2, S_GLOBAL, T_INT, $4, 0, K_GLOBALARRAY);
        $$ = (ASTNode*) newASTNode(AST_VARDECL);
        $$->strval = $2;
        $$->strNeedsFreed = 1;
        $$->ival = $4;
        $$->valType = T_INT;
        $$->varKind = K_GLOBALARRAY;
    }

parameters: /*empty*/
    { $$ = NULL; paramCount = 0; }
  | paramdecl
    {
        $$ = $1;
    }
  | paramdecl COMMA parameters
    {
	if (debug) fprintf(stderr,"multiple parameters!\n");
    	$1->next = $3;
	$$ = $1;
    }

paramdecl: KWINT ID
    {
	if (debug) fprintf(stderr,"int parameter %s\n", $2);
    	addSymbol(symbolTable, $2, S_LOCAL, T_INT, 0, 0, K_PARAM);
	//Symbol* sym = findSymbol(symbolTable, $2);
	//if (!sym) {
        //    fprintf(stderr, "Error: assignment to undeclared identifier '%s'\n", $2);
        //    exit(1);
        //}
	$$ = (ASTNode*) newASTNode(AST_VARDECL);
    	$$->strval = $2;
    	$$->strNeedsFreed = 1;
    	$$->ival = T_INT;
	$$->valType = T_INT;
	$$->varKind = K_PARAM;
        fprintf(stderr, "DEBUG DECL OFFSET COPY: name=%s offset=%d kind=%d\n", $2, 0, K_PARAM);
	paramCount++;
    }
  | KWSTRING ID
    {
	if (debug) fprintf(stderr,"string parameter %s\n", $2);
	addSymbol(symbolTable, $2, S_LOCAL, T_STRING, 0, 0, K_PARAM);
    	//Symbol* sym = findSymbol(symbolTable, $2);
        //if (!sym) {
        //    fprintf(stderr, "Error: assignment to undeclared identifier '%s'\n", $2);
        //    exit(1);
        //}
	$$ = (ASTNode*) newASTNode(AST_VARDECL);
    	$$->strval = $2;
    	$$->strNeedsFreed = 1;
    	$$->ival = T_STRING;
	$$->valType = T_STRING;
	$$->varKind = K_PARAM;
        fprintf(stderr, "DEBUG DECL OFFSET COPY: name=%s offset=%d kind=%d\n", $2, 0, K_PARAM);
	paramCount++;
    }

localvars: /*empty*/
    { $$ = NULL; localVarCount = 0; }
  | KWLOCAL localdecl SEMICOLON localvars
    {
    	if (debug) fprintf(stderr,"local variables!\n");
        $2->next = $4;
        $$ = $2;
    }

localdecl: KWINT ID
    {
	if (debug) fprintf(stderr,"local int declaration %s\n", $2);
        // Add local variable to symbol table
        addSymbol(symbolTable, $2, S_LOCAL, T_INT, 0, 0, K_LOCAL);
        //Symbol* sym = findSymbol(symbolTable, $2);
        //if (!sym) {
        //    fprintf(stderr, "Error: assignment to undeclared identifier '%s'\n", $2);
        //    exit(1);
        //}
	$$ = (ASTNode*) newASTNode(AST_VARDECL);
        $$->strval = $2;
        $$->strNeedsFreed = 1;
        $$->ival = T_INT;
        $$->valType = T_INT;
	$$->varKind = K_LOCAL;
	fprintf(stderr, "DEBUG DECL OFFSET COPY: name=%s offset=%d kind=%d\n", $2, 0, K_LOCAL);
	
localVarCount++;  // Increment local variable count
    }
  | KWSTRING ID
    {
	if (debug) fprintf(stderr,"local string declaration %s\n", $2);
        // Add local string variable to symbol table
        addSymbol(symbolTable, $2, S_LOCAL, T_STRING, 0, 0, K_LOCAL);
        //Symbol* sym = findSymbol(symbolTable, $2);
        //if (!sym) {
        //    fprintf(stderr, "Error: assignment to undeclared identifier '%s'\n", $2);
        //    exit(1);
        //}
	$$ = (ASTNode*) newASTNode(AST_VARDECL);
        $$->strval = $2;
        $$->strNeedsFreed = 1;
        $$->ival = T_STRING;
	$$->valType = T_STRING;
	$$->varKind = K_LOCAL;
        fprintf(stderr, "DEBUG DECL OFFSET COPY: name=%s offset=%d kind=%d\n", $2, 0, K_LOCAL);
	localVarCount++;  // Increment local variable count
    }

ifthenelse: KWIF LPAREN boolexpr RPAREN KWTHEN LBRACE statements RBRACE KWELSE LBRACE statements RBRACE
    {
	$$ = (ASTNode*) newASTNode(AST_IFTHEN);
    	$$->child[0] = $3;
	$$->child[1] = $7;
	$$->child[2] = $11;
    }

whileloop: KWWHILE LPAREN boolexpr RPAREN KWDO LBRACE statements RBRACE
    {
   	$$ = (ASTNode*) newASTNode(AST_WHILE);
        $$->child[0] = $3;
        $$->child[1] = $7; 
    }

boolexpr: expression RELOP expression
    {
    	$$ = (ASTNode*) newASTNode(AST_RELEXPR);
	$$->ival = $2;
        $$->child[0] = $1;
        $$->child[1] = $3;
    }

returnstmt: KWRETURNVAL expression SEMICOLON
    {
    	$$ = (ASTNode*) newASTNode(AST_ASSIGNMENT);
	$$->strval = strdup("returnvalue");
        $$->strNeedsFreed = 1;
        $$->child[0] = $2;
    }
%%

/******* Functions *******/
// External variables from lex
extern FILE *yyin;

int main(int argc, char **argv)
{
   int stat;
   int doAssembly = 1;
   int doDumpAST = 0;
   char *inputFilename = NULL;
   char *outputFilename = NULL;
   FILE *outputFile = stdout;

   for (int i = 1; i < argc; i++) {
      if (strcmp(argv[i], "-d") == 0) {
         doDumpAST = 1;
         doAssembly = 0;
      } else if (strcmp(argv[i], "-t") == 0) {
         debug = 1;
      } else if (argv[i][0] == '-') {
         fprintf(stderr, "Error unknown option '%s'\n", argv[i]);
         return 1;
      } else {
         inputFilename = argv[i];
	 char *ext = strrchr(inputFilename, '.');
	 if (!ext || strcmp(ext, ".j") != 0) {
	    fprintf(stderr, "Error: input file must have a .j extension\n");
	    return 1;
	 }

	 yyin = fopen(inputFilename, "r");
	 if (!yyin) {
	    fprintf(stderr, "Error: unable to open input file '%s'\n", inputFilename);
	    return 1;
	 }

         int baseLen = ext - inputFilename;
         outputFilename = malloc(baseLen + 3); // +3 for ".s" and null terminator
         if (!outputFilename) {
            fprintf(stderr, "Error: memory allocation failed\n");
            fclose(yyin);
            return 1;
         }
         strncpy(outputFilename, inputFilename, baseLen);
         strcpy(outputFilename + baseLen, ".s");
      }
   }

   if (!yyin) yyin = stdin;
   
   if (inputFilename && doAssembly && !doDumpAST) {
      outputFile = fopen(outputFilename, "w");
      if (!outputFile) {
         fprintf(stderr, "Error: unable to open output file '%s'\n", outputFilename);
         fclose(yyin);
         free(outputFilename);
         return 1;
      }
   }

   symbolTable = newSymbolTable();
   stat = yyparse();
   if (doAssembly && !stat)
      genCodeFromASTree(astRoot, 0, outputFile);
   else
      printASTree(astRoot, 0, stdout);
   if (yyin && yyin != stdin) {
      fclose(yyin);
   }
   if (outputFile && outputFile != stdout) {
      fclose(outputFile);
   }
   free(outputFilename);
   freeAllSymbols(symbolTable);
   free(symbolTable);
   freeASTree(astRoot);
   freeStrings();
   yylex_destroy();
   return stat;
}

extern int yylineno; // from lex

int yyerror(char *s)
{
   fprintf(stderr, "Error: line %d: %s\n", yylineno, s);
   return 0;
}

int yywrap()
{
   return(1);
}
