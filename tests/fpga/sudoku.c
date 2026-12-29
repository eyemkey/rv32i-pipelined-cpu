// Solves a sudoku with backtracking: try a digit in the first empty cell, solve the rest the same
// way, and if that fails, take the digit back and try the next one.
#include "printf.h"

// const, because a reset doesn't restore memory. main copies it into grid at every start
static const char *const puzzle[9] = {
    "53..7....",
    "6..195...",
    ".98....6.",
    "8...6...3",
    "4..8.3..1",
    "7...2...6",
    ".6....28.",
    "...419..5",
    "....8..79",
};

static uint8_t grid[9][9];  // 0 is an empty cell
static int tries;

static int fits(int row, int column, int digit)
{
    int box_row = row - row % 3, box_column = column - column % 3;
    for (int i = 0; i < 9; i++)
        if (grid[row][i] == digit || grid[i][column] == digit
            || grid[box_row + i / 3][box_column + i % 3] == digit)
            return 0;
    return 1;
}

// Fills the cells from number cell on (0 to 80, row by row). Returns 1 when the grid is solved
static int solve(int cell)
{
    if (cell == 81)
        return 1;
    int row = cell / 9, column = cell % 9;
    if (grid[row][column] != 0)
        return solve(cell + 1);
    for (int digit = 1; digit <= 9; digit++) {
        if (!fits(row, column, digit))
            continue;
        grid[row][column] = (uint8_t)digit;
        tries++;
        if (solve(cell + 1))
            return 1;
        grid[row][column] = 0;  // it led nowhere, take it back
    }
    return 0;
}

static void print_grid(void)
{
    for (int row = 0; row < 9; row++) {
        if (row == 3 || row == 6)
            printf("------+-------+------\n");
        for (int column = 0; column < 9; column++) {
            if (column == 3 || column == 6)
                printf("| ");
            printf("%c ", grid[row][column] ? '0' + grid[row][column] : '.');
        }
        printf("\n");
    }
}

int main(void)
{
    for (int row = 0; row < 9; row++)
        for (int column = 0; column < 9; column++)
            if (puzzle[row][column] != '.')  // start.S already cleared the grid
                grid[row][column] = (uint8_t)(puzzle[row][column] - '0');

    printf("\nPuzzle:\n");
    print_grid();
    if (!solve(0)) {
        printf("No solution\n");
        return 1;
    }
    printf("\nSolved after trying %d digits:\n", tries);
    print_grid();
    return 0;
}
