# Discard the staged work of the task run

Removes every staged row and every done mark of the run with a `run_key`
in progress. The next attempt with the same key then runs every plan
again. Without this call, a retry skips each plan that is done.

## Usage

``` r
run_discard(tables)
```

## Arguments

- tables:

  The `tables` argument of the action.

## Value

`TRUE` when it discarded a run, `FALSE` outside a run with a `run_key`.
Invisibly.

## Details

Call it in the last plan or in `action_after_fn`, just before the action
stops the run. Use it when the run finds that the data it pulled are
wrong, for example when a check of the staged rows fails because a
source was incomplete. A retry then pulls the data again instead of
checking the same rows again.

The run keeps its date and its plan list. A forked plan MUST NOT call
it.
