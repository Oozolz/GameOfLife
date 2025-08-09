#include <assert.h>
#include <cuda_runtime.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#define MAIN_BUFFER 0
#define SWAP_BUFFER 1
#define INIT_RAND 1
#define INIT_ZERO 0
#define BYTES_PER_THREAD 1

typedef struct gol {
  int width;
  int height;
  char *cells;
  char *cells_swap;
} GOL_STRUCT;

__device__ int get_bit(char *byte, int i) { return (*byte & (1 << i)) >> i; }
__device__ void set_bit(char *byte, int i) { *byte |= (1 << i); }
__device__ void clear_bit(char *byte, int i) { *byte &= ~(1 << i); }

__device__ int get_cell_state(char *cells, int width_bytes, int x, int y) {

  int byte_index = y * width_bytes + x / 8;
  return (cells[byte_index] & (1 << (x % 8))) >> (x % 8);
}

__device__ int get_neighbourhood(char *cells, int height, int width_bytes,
                                 int x, int y, bool wrap) {
  int n = 0;
  int ne = 0;
  int e = 0;
  int se = 0;
  int s = 0;
  int sw = 0;
  int w = 0;
  int nw = 0;
  if (!wrap) {
    n = y > 0 ? get_cell_state(cells, width_bytes, x, y - 1) : 0;
    nw = (y > 0 && x > 0)
             ? get_cell_state(cells, width_bytes, x - 1, y - 1)
             : 0;
    w = (x > 0) ? get_cell_state(cells, width_bytes, x - 1, y) : 0;
    sw = (y + 1 < height && x > 0)
             ? get_cell_state(cells, width_bytes, x - 1, y + 1)
             : 0;
    s = (y + 1 < height) ? get_cell_state(cells, width_bytes, x, y + 1)
                         : 0;
    se = (y + 1 < height && x + 1 < width_bytes * 8)
             ? get_cell_state(cells, width_bytes, x + 1, y + 1)
             : 0;
    e = (x + 1 < width_bytes * 8)
            ? get_cell_state(cells, width_bytes, x + 1, y)
            : 0;
    ne = (x + 1 < width_bytes * 8 && y > 0)
             ? get_cell_state(cells, width_bytes, x + 1, y - 1)
             : 0;
  } else {
    int xL = (x == 0) ? width_bytes * 8 - 1 : x - 1;
    int xR = (x + 1 == width_bytes * 8) ? 0 : x + 1;
    int yU = (y == 0) ? height - 1 : y - 1;
    int yD = (y + 1 == height) ? 0 : y + 1;
    // Now use these indice%
    nw = get_cell_state(cells, width_bytes, xL, yU);
    n = get_cell_state(cells, width_bytes, x, yU);
    ne = get_cell_state(cells, width_bytes, xR, yU);
    w = get_cell_state(cells, width_bytes, xL, y);
    se = get_cell_state(cells, width_bytes, xR, yD);
    sw = get_cell_state(cells, width_bytes, xL, yD);
    s = get_cell_state(cells, width_bytes, x, yD);
    e = get_cell_state(cells, width_bytes, xR, y);
  }
  return n + ne + e + se + s + sw + w + nw;
}

__global__ void step_gol_kernel(char *cells, char *cells_swap,
                                size_t width_bytes, size_t height, bool wrap) {
  size_t tid = blockIdx.x * blockDim.x + threadIdx.x;
  size_t total_bytes = width_bytes * height;

  for (int i = 0; i < BYTES_PER_THREAD; i++) {
    size_t byte_index = tid * BYTES_PER_THREAD + i;

    if (byte_index >= total_bytes)
      continue; // skip invalid byte_index, don’t return!

    size_t y = byte_index / width_bytes;
    size_t x_byte = byte_index % width_bytes;

    for (int bit_index = 0; bit_index < 8; bit_index++) {
      int x = (int)(x_byte * 8 + bit_index);

      // Boundary check to avoid invalid access in get_cell_state
      if (x < 0 || y >= height || x >= (int)(width_bytes * 8)) {
        // Skip bits outside grid
        clear_bit(&cells_swap[byte_index], bit_index);
        continue;
      }

      int current_state = get_cell_state(cells, width_bytes, x, y);
      int neighbours =
          get_neighbourhood(cells, height, width_bytes, x, y, wrap);

      clear_bit(&cells_swap[byte_index], bit_index);

      if (current_state == 1) {
        if (neighbours == 2 || neighbours == 3)
          set_bit(&cells_swap[byte_index], bit_index);
      } else {
        if (neighbours == 3)
          set_bit(&cells_swap[byte_index], bit_index);
      }
    }
  }
}

int get_cell_state(GOL_STRUCT *gol, int x, int y) {
  if (x >= gol->width * 8 || y >= gol->height) {
    return -1;
  } else {
    int byte_index = y * gol->width + x / 8;
    return (gol->cells[byte_index] & (1 << (x % 8))) >> (x % 8);
  }
}

int main() {
  int width_bytes = 80000 / 8;
  int height = 80000;
  srand(time(NULL));
  struct timespec ts;
  ts.tv_sec = 0;
  ts.tv_nsec = 100000000L;
  GOL_STRUCT *gol = (GOL_STRUCT *)malloc(sizeof(GOL_STRUCT));
  gol->width = width_bytes;
  gol->height = height;
  gol->cells = (char *)malloc(sizeof(char) * gol->width * gol->height);

  for (int i = 0; i < gol->height * gol->width; i++) {
    gol->cells[i] = rand() % 256;
  }

  size_t buf_size = width_bytes * height;
  char *d_cells, *d_cells_swap;
  cudaError_t err = cudaMalloc(&d_cells, buf_size);
  if (err != cudaSuccess) {
    printf("cudaMalloc d_cells failed: %s\n", cudaGetErrorString(err));
    exit(1);
  }
  err = cudaMalloc(&d_cells_swap, buf_size);
  if (err != cudaSuccess) {
    printf("cudaMalloc d_cells failed: %s\n", cudaGetErrorString(err));
    exit(1);
  }
  cudaMemcpy(d_cells, gol->cells, buf_size, cudaMemcpyHostToDevice);
  cudaMemset(d_cells_swap, 0, buf_size);

  size_t total_bytes = width_bytes * height;
  size_t threads = (total_bytes + BYTES_PER_THREAD - 1) / BYTES_PER_THREAD;
  int threadsPerBlock = 256;
  int blocks = (threads + threadsPerBlock - 1) / threadsPerBlock;

  printf("Launching %d blocks of %d threads (%zu total threads) to cover %zu "
         "bytes\n",
         blocks, threadsPerBlock, threads, total_bytes);

  while (true) {
    printf("step\n");
    cudaMemset(d_cells_swap, 0, buf_size);

    step_gol_kernel<<<blocks, threadsPerBlock>>>(d_cells, d_cells_swap,
                                                 width_bytes, height, true);

    cudaError_t err = cudaGetLastError();
    if (err != cudaSuccess) {
      printf("CUDA error: %s\n", cudaGetErrorString(err));
      break;
    }

    cudaDeviceSynchronize();
    cudaMemcpy(gol->cells, d_cells_swap, buf_size, cudaMemcpyDeviceToHost);

    char *tmp = d_cells;
    d_cells = d_cells_swap;
    d_cells_swap = tmp;
  }

  cudaFree(d_cells);
  cudaFree(d_cells_swap);
  free(gol->cells);
  free(gol->cells_swap);
  free(gol);
  return 0;
}
