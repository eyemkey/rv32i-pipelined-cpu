// Finds the shortest way through a maze with breadth-first search (BFS). It visits the cells in
// order of distance: first everything 1 step away, then 2 steps, and so on. So the first time it
// reaches the end, it has used the fewest steps.
#include "printf.h"

#define ROWS    11
#define COLUMNS 31

static const char *const maze[ROWS] = {
    "###############################",
    "#S    #       #     #         #",
    "# ### # ##### # ### # ####### #",
    "#   #   #   #   #   #   #     #",
    "### ##### # ##### ##### # #####",
    "#   #     #     #     # #     #",
    "# ### ######### # ### # ##### #",
    "#     #       # #   #   #   # #",
    "# ##### ##### # ### ##### # # #",
    "#           #     #       #  E#",
    "###############################",
};

typedef struct {
    int row, column;
} cell_t;

static cell_t queue[ROWS * COLUMNS];         // cells that are reached but not explored yet
static cell_t came_from[ROWS][COLUMNS];      // the cell before each one, to walk back at the end
static uint8_t visited[ROWS][COLUMNS];
static uint8_t on_path[ROWS][COLUMNS];

static const cell_t directions[4] = {{-1, 0}, {1, 0}, {0, -1}, {0, 1}};

int main(void)
{
    int head = 0, tail = 0;  // take from the head, add at the tail
    cell_t start = {1, 1}, end = {0, 0};

    queue[tail++] = start;
    visited[start.row][start.column] = 1;
    while (head < tail) {
        cell_t now = queue[head++];
        if (maze[now.row][now.column] == 'E') {
            end = now;
            break;
        }
        for (int i = 0; i < 4; i++) {
            cell_t next = {now.row + directions[i].row, now.column + directions[i].column};
            if (maze[next.row][next.column] == '#' || visited[next.row][next.column])
                continue;
            visited[next.row][next.column] = 1;
            came_from[next.row][next.column] = now;
            queue[tail++] = next;
        }
    }
    if (end.row == 0) {
        printf("\nNo way out\n");
        return 1;
    }

    int steps = 0;
    cell_t c = end;
    while (c.row != start.row || c.column != start.column) {
        on_path[c.row][c.column] = 1;
        steps++;
        c = came_from[c.row][c.column];
    }

    printf("\nShortest way: %d steps, %d cells explored\n", steps, head);
    for (int row = 0; row < ROWS; row++) {
        for (int column = 0; column < COLUMNS; column++) {
            char symbol = maze[row][column];
            printf("%c", symbol == ' ' && on_path[row][column] ? '.' : symbol);
        }
        printf("\n");
    }
    return 0;
}
