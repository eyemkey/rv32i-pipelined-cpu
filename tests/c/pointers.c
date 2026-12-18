// A linked list, a switch, and function pointers: loads that feed loads, and JALR through tables.
#include <stddef.h>

typedef struct node { int value; struct node *next; } node_t;

static node_t nodes[20];

static int add(int a, int b) { return a + b; }
static int subtract(int a, int b) { return a - b; }
static int flip(int a, int b) { return a ^ b; }
static int (*const operations[])(int, int) = {add, subtract, flip};

static int __attribute__((noinline)) days(int month)
{
    switch (month) {
    case 1: return 31;
    case 2: return 28;
    case 3: return 31;
    case 4: return 30;
    case 5: return 31;
    case 6: return 30;
    case 7: return 31;
    case 8: return 31;
    case 9: return 30;
    case 10: return 31;
    case 11: return 30;
    case 12: return 31;
    default: return 0;
    }
}

int main(void)
{
    node_t *head = NULL;
    for (int i = 0; i < 20; i++) {
        nodes[i].value = i;
        nodes[i].next = head;
        head = &nodes[i];
    }
    node_t *reversed = NULL;
    while (head) {
        node_t *next = head->next;
        head->next = reversed;
        reversed = head;
        head = next;
    }
    int sum = 0, expected = 0;
    for (node_t *n = reversed; n; n = n->next) {
        if (n->value != expected++)
            return 1;
        sum += n->value;
    }
    if (sum != 190)
        return 2;

    int x = 100;
    for (volatile int i = 0; i < 6; i++)
        x = operations[i % 3](x, i + 7);
    if (x != 101)
        return 3;

    int total = 0;
    for (int m = 0; m <= 13; m++)
        total += days(m);
    return total == 365 ? 0 : 4;
}
