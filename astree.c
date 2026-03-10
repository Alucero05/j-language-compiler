//
// Abstract Syntax Tree Implementation
// - see "astree.h" for type definitions
// - the tree is made up of nodes of type ASTNode
// - the root node must be of type AST_PROGRAM
// - child nodes are linked by the "child[]" array, and
//   each type of node has its own children types
// - a special "child" node (the AST is a tree) uses
//   the "next" pointer to point to a "sibling"-type
//   node that is the next in a list (such as statements)
//
// Copyright (C) 2025 Jonathan Cook
//
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include "astree.h"
extern Symbol** symbolTable;

#define MAX_STRING 100
char* savedStrings[MAX_STRING];
int lastStringIndex = 0;
int stringLabelCounter = 0;
char* argReg32[] = { "%edi", "%esi", "%edx", "%ecx", "%r8d", "%r9d" };
char* argReg64[] = { "%rdi", "%rsi", "%rdx", "%rcx", "%r8", "%r9" };

// Create a new AST node
// - allocates space and initializes node type, zeros other stuff out
// - returns pointer to new node
ASTNode* newASTNode(ASTNodeType type)
{
    int i;
    ASTNode* node = (ASTNode*) malloc(sizeof(ASTNode));
    if (node == NULL)
    	return NULL;
    node->type = type;
    node->valType = T_INT;
    node->varKind = K_GLOBAL;
    node->ival = 0;
    node->strval = 0;
    node->strNeedsFreed = 0;
    node->next = 0;
    node->offset = 0;
    for (i=0; i < ASTNUMCHILDREN; i++)
	node->child[i] = 0;
    return node;
}

// Generate an indentation string prefix
// - this is a helper function for use in printing the abstract
//   syntax tree with indentation used to indicate tree depth.
// - NOT thread safe! (uses a static char array to hold prefix)
#define INDENTAMT 3
static char* levelPrefix(int level)
{
    static char prefix[128]; // static so that it can be returned safely
    int i;
    for (i=0; i < level*INDENTAMT && i < 126; i++)
	prefix[i] = ' ';
    prefix[i] = '\0';
    return prefix;
}

// Free an entire ASTree, along with string data it has
// - a node must have strNeedsFreed to non-zero in order
//   for its strval to be freed
void freeASTree(ASTNode* node)
{
    if (!node)
	return;
    freeASTree(node->child[0]);
    freeASTree(node->child[1]);
    freeASTree(node->child[2]);
    freeASTree(node->next);
    if (node->strNeedsFreed && node->strval)
	free(node->strval);
    free(node);
}

// Print the abstract syntax tree starting at the given node
// - this is a recursive function, your initial call should
//   pass 0 in for the level parameter
// - comments in code indicate types of nodes and where they
//   are expected; this helps you understand what the AST looks like
// - "out" is the file to output to, can be "stdout" or other file handle
void printASTree(ASTNode* node, int level, FILE *out)
{
    if (!node)
	return;
    fprintf(out,"%s",levelPrefix(level)); // note: no newline printed here!
    switch (node->type) {
      case AST_PROGRAM:
	fprintf(out,"Whole Program AST:\n");
	fprintf(out,"%s--globalvars--\n",levelPrefix(level+1));
	printASTree(node->child[0],level+1,out); // child 0 is gobal var decls
	fprintf(out,"%s--functions--\n",levelPrefix(level+1));
	printASTree(node->child[1],level+1,out); // child 1 is function defs
	fprintf(out,"%s--program--\n",levelPrefix(level+1));
	printASTree(node->child[2],level+1,out); // child 2 is program
	break;
      case AST_VARDECL:
	fprintf(out,"Variable declaration (%s)",node->strval); // var name
	if (node->valType == T_INT)
	    if (node->varKind != K_GLOBALARRAY)
		fprintf(out," type int\n");
	    else
		fprintf(out," type int array size %d\n",node->ival);
	else if (node->valType == T_LONG)
	    fprintf(out," type long\n");
	else if (node->valType == T_STRING)
	    fprintf(out," type string\n");
	else
	    fprintf(out," type unknown (%d)\n", node->valType);
	break;
      case AST_FUNCTION:
	fprintf(out,"Function def (%s)\n",node->strval); // function name
	fprintf(out,"%s--params--\n",levelPrefix(level+1));
	printASTree(node->child[0],level+1,out); // child 0 is param list
	fprintf(out,"%s--locals--\n",levelPrefix(level+1));
	printASTree(node->child[2],level+1,out); // child 2 is local vars
	fprintf(out,"%s--body--\n",levelPrefix(level+1));
	printASTree(node->child[1],level+1,out); // child 1 is body (stmt list)
	break;
      case AST_SBLOCK: // we don't use this node type
	fprintf(out,"Statement block\n");
	printASTree(node->child[0],level+1,out); // child 0 is statement list
	break;
      case AST_FUNCALL:
	fprintf(out,"Function call (%s)\n",node->strval); // func name
	printASTree(node->child[0],level+1,out); // child 0 is argument list
	break;
      case AST_ARGUMENT:
	fprintf(out,"Funcall argument\n");
	printASTree(node->child[0],level+1,out); // child 0 is argument expr
	break;
      case AST_ASSIGNMENT:
	fprintf(out,"Assignment to (%s) ", node->strval);
	if (node->varKind == K_GLOBALARRAY) { //child[1]) {
	    fprintf(out,"array var\n");
	    fprintf(out,"%s--index--\n",levelPrefix(level+1));
	    printASTree(node->child[1],level+1,out);
	} else
	    fprintf(out,"simple var\n");
 	fprintf(out,"%s--right hand side--\n",levelPrefix(level+1));
	printASTree(node->child[0],level+1,out); // child 1 is right hand side
	break;
      case AST_WHILE:
	fprintf(out,"While loop\n");
	printASTree(node->child[0],level+1,out); // child 0 is condition expr
	fprintf(out,"%s--body--\n",levelPrefix(level+1));
	printASTree(node->child[1],level+1,out); // child 1 is loop body
	break;
      case AST_IFTHEN:
	fprintf(out,"If then\n");
	printASTree(node->child[0],level+1,out); // child 0 is condition expr
	fprintf(out,"%s--ifpart--\n",levelPrefix(level+1));
	printASTree(node->child[1],level+1,out); // child 1 is if body
	fprintf(out,"%s--elsepart--\n",levelPrefix(level+1));
	printASTree(node->child[2],level+1,out); // child 2 is else body
	break;
      case AST_EXPRESSION: // only for binary op expression
	fprintf(out,"Expression (op %d,%c)\n",node->ival,node->ival);
	printASTree(node->child[0],level+1,out); // child 0 is left side
	printASTree(node->child[1],level+1,out); // child 1 is right side
	break;
      case AST_RELEXPR: // only for relational op expression
	fprintf(out,"Relational Expression (op %d,%c)\n",node->ival,node->ival);
	printASTree(node->child[0],level+1,out); // child 0 is left side
	printASTree(node->child[1],level+1,out); // child 1 is right side
	break;
      case AST_VARREF:
	fprintf(out,"Variable ref (%s)",node->strval); // var name
	if (node->varKind == K_GLOBALARRAY) { //child[0]) {
	    fprintf(out," array ref\n");
	    printASTree(node->child[0],level+1,out);
	} else
	    fprintf(out,"\n");
	break;
      case AST_CONSTANT: // for both int and string constants
	if (node->valType == T_INT)
	    fprintf(out,"Int Constant = %d\n",node->ival);
	else if (node->valType == T_STRING)
	    fprintf(out,"String Constant = (%s)\n",node->strval);
	else if (node->valType == T_RETURNVAL)
	    fprintf(out,"Return Value\n");
	else
	    fprintf(out,"Unknown Constant\n");
	break;
      default:
	fprintf(out,"Unknown AST node!\n");
    }
    // IMPORTANT: walks down sibling list (for nodes that form lists, like
    // declarations, functions, parameters, arguments, and statements)
    printASTree(node->next,level,out);
}

/**
 * Adds a string to the rodata section
 * @param str The string to add (with quotes)
 * @return The index of the string in the savedStrings array, or -1 on error
 */
int addString(char *str) {
    if (lastStringIndex >= MAX_STRING) {
        return -1;
    }

    for (int i = 0; i < lastStringIndex; i++) {
        if (strcmp(savedStrings[i], str) == 0) {
            return i;
        }
    }

    savedStrings[lastStringIndex] = strdup(str);
    return lastStringIndex++;
}

void freeStrings() {
    for (int i = 0; i < lastStringIndex; i++) {
        free(savedStrings[i]);
        savedStrings[i] = NULL;
    }
    lastStringIndex = 0;
}

static int getUniqueLabelID()
{
   static int lid = 100;
   return lid++;
}

// Helper function to count local variables in a function
int countLocalVars(ASTNode* localVarsList) {
    int count = 0;
    ASTNode* current = localVarsList;
    while (current) {
        count++;
        current = current->next;
    }
    return count;
}

// Helper function to count parameters in a function
int countParameters(ASTNode* paramsList) {
    int count = 0;
    ASTNode* current = paramsList;
    while (current) {
        count++;
        current = current->next;
    }
    return count;
}

// Helper function to set parameter offsets
void assignParameterOffsets(ASTNode* paramList) {
    int offset = -16;  // Starting offset for parameters
    ASTNode* current = paramList;
    
    fprintf(stderr, "BEGIN assignParameterOffsets\n");
    
    while (current) {
        if (current->type == AST_VARDECL) {
            current->offset = offset;
            current->varKind = K_PARAM;
            
            // Update symbol table with same offset
            Symbol* sym = findSymbol(symbolTable, current->strval);
            if (sym) {
                sym->offset = offset;
                sym->kind = K_PARAM;
                fprintf(stderr, "PARAM OFFSET ASSIGNED: name=%s, offset=%d\n", 
                        current->strval, offset);
            } else {
                fprintf(stderr, "WARNING: Parameter %s not found in symbol table\n", 
                        current->strval);
            }
            
            offset -= 8;  // Next parameter offset (assuming 8-byte alignment)
        }
        current = current->next;
    }
    
    fprintf(stderr, "END assignParameterOffsets\n");
}

// Helper function to set local variable offsets
void assignLocalOffsets(ASTNode* localList) {
    int offset = -40;  // Starting offset for locals (after saved registers)
    ASTNode* current = localList;
    
    fprintf(stderr, "BEGIN assignLocalOffsets\n");
    
    while (current) {
        if (current->type == AST_VARDECL) {
            current->offset = offset;
            current->varKind = K_LOCAL;
            
            // Update symbol table with same offset
            Symbol* sym = findSymbol(symbolTable, current->strval);
            if (sym) {
                sym->offset = offset;
                sym->kind = K_LOCAL;
                fprintf(stderr, "LOCAL OFFSET ASSIGNED: name=%s, offset=%d\n", 
                        current->strval, offset);
            } else {
                fprintf(stderr, "WARNING: Local var %s not found in symbol table\n", 
                        current->strval);
            }
            
            offset -= 8;  // Next local variable offset (assuming 8-byte alignment)
        }
        current = current->next;
    }
    
    fprintf(stderr, "END assignLocalOffsets\n");
}

//
// Below here is code for generating our output assembly code from
// an AST. You will probably want to move some things from the
// grammar file (.y file) over here, since you will no longer be
// generating code in the grammar file. You may have some global
// stuff that needs accessed from both, in which case declare it in
// one and then use "extern" to reference it in the other.

// Generate assembly code from AST
// - this function should look _alot_ like the print function;
//   indeed, the best way to start would be to copy over the
//   code from printASTree() and change all the recursive calls
//   to this function; then, instead of printing info, we are
//   going to print assembly code. Easy!
// - @param node is the current node being processed
// - @param hval is a helper value parameter that can be used to keep
//   track of value for you -- I use it only in two places, to keep
//   track of arguments (position) and then to use the correct argument register
//   and to keep a label ID for conditional jumps on AST_RELEXPR
//   nodes; otherwise this helper value can just be 0
// - param out is the output file handle. Use "fprintf(out,..."
//   instead of printf(...); call it with "stdout" for terminal output
//   (see printASTree() code for how it uses the output file handle)
//
void genCodeFromASTree(ASTNode* node, int hval, FILE *out)
{
    if (!node)
	return;

    char *instr = NULL;

    switch (node->type) {
	case AST_PROGRAM:
	    // Comment header
	    fprintf(out, "#\n# x86-64 assembly output\n#\n");
	    
	    // emit .rodata section
            fprintf(out, "\n#\n# Constant strings\n#\n\t.section\t.rodata\n");
            for (int i = 0; i < lastStringIndex; i++) {
                fprintf(out, ".SC%d:   .string %s\n", i, savedStrings[i]);
            }    	    

	    // emit global variable
	    fprintf(out, "\n#\n# Globals section\n#\n\t.section\t.data\n");

	    // Emit global variables for functions
            //emitFunctionGlobals(node->child[1], out);

	    ASTNode* g = node->child[0]; // globals
	    while (g) {
    	    	if (g->type == AST_VARDECL) {
    	    	    if (g->varKind == K_GLOBALARRAY) {
                        // For arrays, use the size stored in ival
                        fprintf(out, "\t.comm   %s,%d,%d\n", g->strval, g->ival * 4, 32);
                    } else {
                        // Normal global variables
                        fprintf(out, "\t.comm   %s,4,4\n", g->strval);
                    }
		}
    		g = g->next;
	    }

	    // Program instructions
            fprintf(out, "\n#\n# Program instructions\n#\n\t.text\n");

	    // main
	    fprintf(out, "#\n# Function main\n#\n");
            fprintf(out, "\t.globl main\nmain:\n");
            fprintf(out, "\tpushq   %%rbp\n\tmovq    %%rsp, %%rbp\n\tsubq    $0, %%rsp\n");
            genCodeFromASTree(node->child[2], hval, out);
            fprintf(out, "\tmovl    $0, %%eax\n\tleave\n\tret\n");

	    // Functions
	    genCodeFromASTree(node->child[1], hval, out);
	
    	    // readInt() library function	    
	    fprintf(out,"#\n# Library function readInt()\n");
       	    fprintf(out, "\t.section\t.rodata\n.LC0:\t.string\t\"%%d\"\n\t.text\n\t.globl\treadInt\n\t.type\treadInt, @function\nreadInt:\n\tpushq\t%%rbp\n\tmovq\t%%rsp, %%rbp\n\tsubq\t$16, %%rsp\n\tleaq\t-12(%%rbp), %%rsi\n\tleaq\t.LC0(%%rip), %%rdi\n\tmovl\t$0, %%eax\n\tcall\tscanf@PLT\n\tmovl\t-12(%%rbp), %%eax\n\tleave\n\tret\n\n");	    

	    // end 
	    fprintf(out, "\t.section .note.GNU-stack,\"\",@progbits\n");
            break;

	case AST_FUNCTION:
	    fprintf(out, "#\n# Function %s\n#\n", node->strval);
	    fprintf(out, "\n\t.globl %s\n%s:\n", node->strval, node->strval);
            fprintf(out, "\tpushq   %%rbp\n\tmovq    %%rsp, %%rbp\n");
            
	    // Count parameters and local variables to make stack space
	    int stackSpace = 48;
	    fprintf(out, "\tsubq    $%d, %%rsp\n", stackSpace);

            // Save parameter values to the stack
	    ASTNode* param = node->child[0];
	    int paramIndex = 0;
	    while (param && paramIndex < 6) {
    		if (param->type == AST_VARDECL) {
		    fprintf(out, "# copy parameter %s to stack (in function)\n", param->strval);
        	    fprintf(out, "\tmovq\t%s, %d(%%rbp)\n", argReg64[paramIndex], param->offset);
        	    paramIndex++;
    	    	}
    	    	param = param->next;
	    } 

	    // Function body
	    genCodeFromASTree(node->child[1], hval, out); // function body
            
	    // Return, restoring the stack
	    fprintf(out, "\tmovl    $0, %%eax\n\tleave\n\tret\n");
	    break;
	
	case AST_FUNCALL:
	    fprintf(out, "# function call to %s\n", node->strval);

	    // Process arguments first
            if (node->child[0]) {
        	ASTNode* arg = node->child[0];
        	int i = 0;

        	while (arg) {
            	    if (arg->type == AST_ARGUMENT && arg->child[0]) {
                	ASTNode* valNode = arg->child[0];
                	fprintf(stderr, "DEBUG FUNCALL ARG %d: ", i);

			fprintf(out, "# create argument %d\n", i);
			if (valNode->type == AST_CONSTANT) {
                            if (valNode->valType == T_STRING) {
                                int labelIndex = addString(valNode->strval);
                                fprintf(out, "# string constant\n");
                                fprintf(out, "\tleaq    .SC%d(%%rip), %%rax\n", labelIndex);
                                fprintf(out, "\tmovq    %%rax, %s\n", argReg64[i]);
                            } else {
                                fprintf(out, "# integer constant\n");
                                fprintf(out, "\tmovl    $%d, %%eax\n", valNode->ival);
                                fprintf(out, "\tmovq    %%rax, %s\n", argReg64[i]);
                            }
                        } else if (valNode->type == AST_VARREF) {
                            if (valNode->varKind == K_GLOBAL) {
                                fprintf(out, "# global variable read\n");
                                fprintf(out, "\tmovl    %s(%%rip), %%eax\n", valNode->strval);
                                fprintf(out, "\tmovq    %%rax, %s\n", argReg64[i]);
                            } else if (valNode->varKind == K_PARAM || valNode->varKind == K_LOCAL) {
                                fprintf(out, "# param/local read (in funcall)\n");
                                fprintf(out, "\tmovl    %d(%%rbp), %%eax\n", valNode->offset);
                                fprintf(out, "\tmovq    %%rax, %s\n", argReg64[i]);
                            } else if (valNode->varKind == K_GLOBALARRAY) {
                                genCodeFromASTree(valNode, 0, out);
				fprintf(out, "\tmovq    %%rax, %s\n", argReg64[i]);
                            }
                        } else {
                            // General expression
                            genCodeFromASTree(valNode, 0, out);
                            fprintf(out, "\tmovq    %%rax, %s\n", argReg64[i]);
                        }	
                	i++;
            	    }
            	    arg = arg->next;
		}
    	    }

            // Call the function
            fprintf(out, "\tcall    %s@PLT\n", node->strval);
	    fprintf(out, "\tmovq    %%rax, %%rdx\n"); // Save return value in %rdx temporarily
	    break;

        case AST_ASSIGNMENT:
            genCodeFromASTree(node->child[0], hval, out);  // evaluate RHS, store in %eax
	    
	    if (node->varKind == K_GLOBALARRAY) {
		fprintf(out, "# array assignment (%s)\n", node->strval);
		fprintf(out, "\tpushq   %%rbx\n");     // save %rbx (optional but safe)
        	fprintf(out, "\tpushq   %%rax\n");     // save RHS value

        	// Calculate index
        	genCodeFromASTree(node->child[1], hval, out); // result in %eax
        	fprintf(out, "\tcltq\n");                // sign-extend to 64 bits
        	fprintf(out, "\tleaq    %s(%%rip), %%rcx\n", node->strval); // base
        	fprintf(out, "\tpopq    %%rbx\n");         // restore RHS
        	fprintf(out, "\tmovl    %%ebx, 0(%%rcx,%%rax,4)\n"); // arr[index] = val
        	fprintf(out, "\tpopq    %%rbx\n");         // restore saved %rbx	
    	    } else if (node->varKind == K_LOCAL || node->varKind == K_PARAM) {
		fprintf(out, "# param/local assignment (%s) (in assignment)\n", node->strval);
	    	fprintf(out, "\tmovl    %%eax, %d(%%rbp)\n", node->offset);
	    } else if (node->varKind == K_GLOBAL) {
		fprintf(out, "# global var assignment (%s)\n", node->strval);
    		fprintf(out, "\tmovl    %%eax, %s(%%rip)\n", node->strval);
	    } else {
    		fprintf(stderr, "INTERNAL ERROR: Unknown varKind %d for assignment to %s\n", node->varKind, node->strval);
    		exit(1);
	    }
	    break;

	case AST_WHILE:
	{
	    int bodyLabel = getUniqueLabelID();    // do body
    	    int condLabel = getUniqueLabelID();    // check condition
    
    	    // 1. Jump to condition check first
    	    fprintf(out, "\tjmp\tLL%d\n", condLabel);
    
    	    // 2. Body label
    	    fprintf(out, "LL%d:\n", bodyLabel);
    	    genCodeFromASTree(node->child[1], hval, out); // body of while
	    
	    // 3. Condition check label
    	    fprintf(out, "LL%d:\n", condLabel);
    	    genCodeFromASTree(node->child[0], bodyLabel, out); // condition jumps to body if true
    	    break;
	}    
	
	case AST_IFTHEN:
	{
    	    int thenLabel = getUniqueLabelID();
    	    int afterLabel = getUniqueLabelID();
    	    
	    genCodeFromASTree(node->child[0], thenLabel, out); 
    	    
    	    // If condition is false, execute the else part
            if (node->child[2]) {
                genCodeFromASTree(node->child[2], hval, out);
            }
	    fprintf(out, "\tjmp     LL%d\n", afterLabel); 
    	    
	    fprintf(out, "LL%d:\n", thenLabel);                
    	    genCodeFromASTree(node->child[1], hval, out);      
    	    
	    fprintf(out, "LL%d:\n", afterLabel);              
    	    break;
	}

        case AST_EXPRESSION:
	    fprintf(out, "# binary expression (%c)\n", node->ival);

            genCodeFromASTree(node->child[0], hval, out);
            fprintf(out, "\tpushq   %%rax\n");

            genCodeFromASTree(node->child[1], hval, out);
            
	    fprintf(out, "\tpopq    %%rcx\n");
            
	    if (node->ival == '+') {
                fprintf(out, "\taddl    %%ecx, %%eax\n");
            } else if (node->ival == '-') {
		fprintf(out, "\tsubl    %%eax, %%ecx\n");
    		fprintf(out, "\tmovl    %%ecx, %%eax\n");
	    }
            break;

	case AST_VARREF:
	    fprintf(stderr, "DEBUG: AST_VARREF %s kind=%d offset=%d\n", node->strval, node->varKind, node->offset);

	    if (node->varKind == K_GLOBALARRAY) {
		fprintf(out, "# array element read\n");

            	// Accessing arr[index]
        	genCodeFromASTree(node->child[0], hval, out); // index in %eax
        	fprintf(out, "\tcltq\n");                // sign-extend %eax to %rax
        	fprintf(out, "\tleaq    %s(%%rip), %%rcx\n", node->strval);
        	fprintf(out, "\tmovl    0(%%rcx,%%rax,4), %%eax\n"); // load arr[index]
	    } else if (node->varKind == K_GLOBAL) {
		fprintf(out, "# global variable read\n");
                fprintf(out, "\tmovl    %s(%%rip), %%eax\n", node->strval);
            } else if (node->varKind == K_PARAM || node->varKind == K_LOCAL) {
		fprintf(out, "# param/local read (in varref)\n");
                fprintf(out, "\tmovl    %d(%%rbp), %%eax\n", node->offset);
            } else {
                fprintf(stderr, "INTERNAL ERROR: Unknown varKind %d for assignment to %s\n", node->varKind, node->strval);
                exit(1);
	    }
	    break;

	case AST_CONSTANT:
    	    if (node->valType == T_INT) {
		fprintf(out, "# integer constant\n");
        	fprintf(out, "\tmovl    $%d, %%eax\n", node->ival);
    	    } else if (node->valType == T_STRING) {
		fprintf(out, "# string constant\n");
        	int labelIndex = addString(node->strval);
        	fprintf(out, "\tleaq    .SC%d(%%rip), %%rax\n", labelIndex);
    	    } else if (node->valType == T_RETURNVAL) {
		fprintf(out, "# return value\n");
    	    	fprintf(out, "\tmovq    %%rdx, %%rax\n");
	    } else {
            	fprintf(stderr, "Error: unknown constant type in AST_CONSTANT\n");
    	    }
    	    break;

	case AST_ARGUMENT:
	    genCodeFromASTree(node->child[0], hval, out);
            break;

	case AST_RELEXPR: // only for relational op expression
	    fprintf(out, "# relational expression (%c)\n", node->ival);

       	    genCodeFromASTree(node->child[0],0,out);  // child 0 is left side
            fprintf(out,"\tpushq   %%rax\n");
            genCodeFromASTree(node->child[1],0,out);  // child 1 is right side
            fprintf(out,"\tpopq    %%rcx\n");
            fprintf(out,"\tcmpl    %%eax, %%ecx\n");
            switch (node->ival) {
         	case '<': instr = "jl"; break;
         	case '>': instr = "jg"; break;
         	case '!': instr = "jne"; break;
         	case '=': instr = "je"; break;
         	default: instr = "unknown relop";
       	    }
       	    fprintf(out,"\t%s\tLL%d\n",instr,hval);        
       	    break;

	case AST_VARDECL:
            // Nothing to do for variable declarations in code gen
            // The space is already allocated in the AST_PROGRAM or AST_FUNCTION
            break;
 
        default:
            fprintf(stderr, "Error: unhandled AST node type %d\n", node->type);
            break;	
    }
    // Next pointer    
    genCodeFromASTree(node->next, hval, out);
}
