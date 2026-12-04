# Role 3 Performance Evaluation

## Local PostgreSQL Benchmark

The baseline dataset contained 180 daily check-ins and 60 panic events.

| Query | Pruning enabled | Pruning disabled |
|---|---:|---:|
| Daily check-ins | 0.038 ms | 0.140 ms |
| Panic events | 0.031 ms | 0.133 ms |

Partition pruning reduced the number of accessed partitions from 25 to 1 for both queries.

| Aggregation | Execution time | Periods |
|---|---:|---:|
| Daily | 23.681 ms | 90 |
| Weekly | 19.012 ms | 13 |
| Monthly | 14.123 ms | 3 |

All aggregation intervals returned 90 check-ins, 83 successes, 7 relapses and 30 panic events.

## Synthetic Scalability Benchmark

The benchmark generated 300 recovery goals, with 300 check-ins and 100 panic events per generated goal.

| Aggregation | Run 1 | Run 2 | Run 3 | Mean |
|---|---:|---:|---:|---:|
| Daily | 171.475 ms | 72.345 ms | 75.553 ms | 106.458 ms |
| Weekly | 107.465 ms | 75.093 ms | 75.063 ms | 85.874 ms |
| Monthly | 70.241 ms | 74.922 ms | 86.105 ms | 77.089 ms |

| Query | Mean with pruning | Mean without pruning |
|---|---:|---:|
| Daily check-ins | 0.075 ms | 0.126 ms |
| Panic events | 0.034 ms | 0.134 ms |

The query optimizer selected index-based access paths for the larger workload.

Each aggregation interval returned 300 check-ins, 275 successes, 25 relapses and 100 panic events for the selected synthetic goal.

The transaction was rolled back, restoring the original 180 check-ins and 60 panic events.

These measurements represent local PostgreSQL execution times. They do not include network latency or browser rendering time.

The larger synthetic workload included 90,000 generated check-ins
and 30,000 generated panic events.

The benchmark measures recovery and panic analytics. It does not
establish journal stress query latency or concurrent-user capacity.
