// Towers of Hanoi: 8 discs take 2^8 - 1 = 255 moves. Every move is checked to be legal.
static int pegs[3][8], height[3], moves, bad;

static void move(int discs, int from, int to, int spare)
{
    if (discs == 0)
        return;
    move(discs - 1, from, spare, to);
    int disc = pegs[from][--height[from]];
    if (height[to] > 0 && pegs[to][height[to] - 1] < disc)
        bad = 1;
    pegs[to][height[to]++] = disc;
    moves++;
    move(discs - 1, spare, to, from);
}

int main(void)
{
    for (int i = 8; i > 0; i--)
        pegs[0][height[0]++] = i;
    move(8, 0, 2, 1);
    if (moves != 255)
        return 1;
    if (bad || height[2] != 8)
        return 2;
    return 0;
}
