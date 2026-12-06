/**
  @file
  @brief Testing mp_prevobs macro

  <h4> SAS Macros </h4>
  @li mp_prevobs.sas
  @li mp_assert.sas
  @li mp_assertscope.sas

  @details mp_prevobs emits statements into a data step, so it is exercised
  inside one and the result is checked after the step.  FETCH -1 reinstates the
  observation one row before the current one.

**/

data work.prevobs_src;
  do id=1 to 5;
    lbl=byte(96+id);
    output;
  end;
run;

/* mp_assertscope uses this SASjs variable when comparing the snapshots. */
%let sasjs_prefix=;
%mp_assertscope(SNAPSHOT)

data work.prevobs_out;
  set work.prevobs_src;
  %mp_prevobs(INIT,history=2)
  if _n_=4 then do;
    %mp_prevobs(FETCH,-1)
    restored=lbl;
    restored_id=id;
    output;
  end;
run;

/* At row 4 retain rows 2 through 4, but not row 1.  Fetching the oldest
  retained row and then the evicted row checks both sides of the boundary. */
data work.prevobs_boundary;
  length probe $ 8;
  set work.prevobs_src;
  %mp_prevobs(INIT,history=2,prefix=boundary)
  if _n_=4 then do;
    %mp_prevobs(FETCH,-2,prefix=boundary)
    probe='oldest';
    output;
    %mp_prevobs(FETCH,0,prefix=boundary)
    probe='current';
    output;
    %mp_prevobs(FETCH,-3,prefix=boundary)
    probe='evicted';
    output;
  end;
run;

%mp_assertscope(COMPARE,
  desc=mp_prevobs does not leak macro scope,
  outds=work.prevobs_scope
)

proc sql noprint;
  select test_result into: scope_result trimmed from work.prevobs_scope;
  select count(*) into: oldest_ok trimmed from work.prevobs_boundary
    where probe='oldest' and id=2 and lbl='b' and boundary_rc=0;
  select count(*) into: current_ok trimmed from work.prevobs_boundary
    where probe='current' and id=4 and lbl='d' and boundary_rc=0;
  select count(*) into: evicted_ok trimmed from work.prevobs_boundary
    where probe='evicted' and boundary_rc ne 0;
quit;

%mp_assert(
  iftrue=(&scope_result=PASS),
  desc=mp_prevobs does not leak macro scope,
  outds=work.test_results
)
%mp_assert(
  iftrue=(&oldest_ok=1),
  desc=Oldest retained observation is restored at the history boundary,
  outds=work.test_results
)
%mp_assert(
  iftrue=(&current_ok=1),
  desc=Current observation can be restored after fetching history,
  outds=work.test_results
)
%mp_assert(
  iftrue=(&evicted_ok=1),
  desc=Observation beyond history is no longer retained,
  outds=work.test_results
)

proc sql noprint;
  select count(*) into: n_rows from work.prevobs_out;
  select restored into: restored from work.prevobs_out(obs=1);
  select restored_id into: restored_id from work.prevobs_out(obs=1);
quit;

%mp_assert(
  iftrue=(&n_rows=1),
  desc=Checking that the fetch of the previous observation succeeded,
  outds=work.test_results
)

%mp_assert(
  iftrue=(%sysfunc(strip(&restored))=c and &restored_id=3),
  desc=Checking that the observation one row back is reinstated,
  outds=work.test_results
)
