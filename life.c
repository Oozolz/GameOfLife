#include <assert.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#define MAIN_BUFFER 0
#define SWAP_BUFFER 1
#define INIT_RAND 1
#define INIT_ZERO 0
typedef struct gol {
  int width;
  int height;
  char *cells;
  char *cells_swap;
} GOL_STRUCT;

int get_bit(char *byte, int i) {
  assert(i >= 0 && i < 8);
  return (*byte & (1 << i)) >> i;
}
void set_bit(char *byte, int i) {
  assert(i >= 0 && i < 8);
  *byte = *byte | (1 << i);
}
void clear_bit(char *byte, int i) {
  assert(i >= 0 && i < 8);
  *byte = *byte & ~(1 << i);
}

int get_cell_state(GOL_STRUCT *gol, int x, int y) {
  if (x >= gol->width * 8 || y >= gol->height) {
    return -1;
  } else {
    int byte_index = y * gol->width + x / 8;
    return get_bit(gol->cells + byte_index, x % 8);
  }
}

int set_cell_state(GOL_STRUCT *gol, int x, int y, int buffer) {
  if (x >= gol->width * 8 || y >= gol->height) {
    return -1;
  } else {
    int byte_index = y * gol->width + x / 8;
    if (buffer == MAIN_BUFFER) {
      set_bit(gol->cells + byte_index, x % 8);
    } else {
      set_bit(gol->cells_swap + byte_index, x % 8);
    }
    return 0;
  }
}

int clear_cell_state(GOL_STRUCT *gol, int x, int y, int buffer) {
  if (x >= gol->width * 8 || y >= gol->height) {
    return -1;
  } else {
    int byte_index = y * gol->width + x / 8;
    if (buffer == MAIN_BUFFER) {
      clear_bit(gol->cells + byte_index, x % 8);
    } else {
      clear_bit(gol->cells_swap + byte_index, x % 8);
    }
    return 0;
  }
}

int get_neighbourhood(GOL_STRUCT *gol, int x, int y, bool wrap) {
  int n = 0;
  int ne = 0;
  int e = 0;
  int se = 0;
  int s = 0;
  int sw = 0;
  int w = 0;
  int nw = 0;
  if (!wrap) {
    n = y > 0 ? get_cell_state(gol, x, y - 1) : 0;
    nw = (y > 0 && x > 0) ? get_cell_state(gol, x - 1, y - 1) : 0;
    w = (x > 0) ? get_cell_state(gol, x - 1, y) : 0;
    sw = (y + 1 < gol->height && x > 0) ? get_cell_state(gol, x - 1, y + 1) : 0;
    s = (y + 1 < gol->height) ? get_cell_state(gol, x, y + 1) : 0;
    se = (y + 1 < gol->height && x + 1 < gol->width * 8)
             ? get_cell_state(gol, x + 1, y + 1)
             : 0;
    e = (x + 1 < gol->width * 8) ? get_cell_state(gol, x + 1, y) : 0;
    ne = (x + 1 < gol->width * 8 && y > 0) ? get_cell_state(gol, x + 1, y - 1)
                                           : 0;
  } else {
    int xL = (x == 0) ? gol->width * 8 - 1 : x - 1;
    int xR = (x + 1 == gol->width * 8) ? 0 : x + 1;
    int yU = (y == 0) ? gol->height - 1 : y - 1;
    int yD = (y + 1 == gol->height) ? 0 : y + 1;
    // Now use these indice%
    nw = get_cell_state(gol, xL, yU);
    n = get_cell_state(gol, x, yU);
    ne = get_cell_state(gol, xR, yU);
    w = get_cell_state(gol, xL, y);
    se = get_cell_state(gol, xR, yD);
    sw = get_cell_state(gol, xL, yD);
    s = get_cell_state(gol, x, yD);
    e = get_cell_state(gol, xR, y);
  }
  return n + ne + e + se + s + sw + w + nw;
}

void step_gol(GOL_STRUCT *gol) {
  for (int y = 0; y < gol->height; y++) {
    for (int x = 0; x < gol->width * 8; x++) {
      int current_state = get_cell_state(gol, x, y);
      int neighborhood_count = get_neighbourhood(gol, x, y, false);
      if (current_state == 1) {
        if (neighborhood_count > 1 && neighborhood_count < 4) {
          set_cell_state(gol, x, y, SWAP_BUFFER);
        }
      }
      if (current_state == 0) {
        if (neighborhood_count == 3) {
          set_cell_state(gol, x, y, SWAP_BUFFER);
        }
      }
    }
  }
  char *tmp = gol->cells;
  gol->cells = gol->cells_swap;
  gol->cells_swap = tmp;
  memset(gol->cells_swap, 0, gol->height * gol->width);
}

int main() {
  srand(time(NULL));
  struct timespec ts;
  ts.tv_sec = 0;
  ts.tv_nsec = 100000000L;
  GOL_STRUCT *gol = malloc(sizeof(GOL_STRUCT));
  gol->width = 8;
  gol->height = 8 * 8;
  gol->cells = malloc(sizeof(char) * gol->width * gol->height);
  gol->cells_swap = malloc(sizeof(char) * gol->width * gol->height);

  for (int i = 0; i < gol->height * gol->width; i++) {
    gol->cells[i] = rand() % 256;
  }
  while (true) {
    printf("\e[1;1H\e[2J");
    for (int y = 0; y < gol->height; y++) {
      for (int x = 0; x < gol->width * 8; x++) {
        if (get_cell_state(gol, x, y) == 0) {
          printf(" ");
        } else {
          printf("@");
        }
      }
      printf("\n");
    }
    nanosleep(&ts, NULL);
    step_gol(gol);
  }
  free(gol->cells);
  free(gol->cells_swap);
  free(gol);
  return 0;
}
