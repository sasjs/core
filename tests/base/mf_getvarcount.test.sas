/**
  @file
  @brief Testing mf_getvarcount macro

  <h4> SAS Macros </h4>
  @li mf_getvarcount.sas
  @li mp_assert.sas
  @li mp_assertscope.sas

**/

data work.all work.nums(keep=num1 num2) work.chars(keep=char1 char2);
  length num1 num2 8 char1 char2 char3 $4;
  call missing (of _all_);
  output;
run;

data work.varcount_handles;
  x=1;
run;

/* caller variables that share a name with the macro's locals must survive the
  call - a local that loses its declaration overwrites them instead.  The call
  uses a type filter so that the loop over the variables runs */
%let dsid=keep me;
%let nvars=keep me;
%let rc=keep me;
%let outcnt=keep me;
%let x=keep me;

%mp_assertscope(SNAPSHOT)
%put scope check:%mf_getvarcount(work.all,typefilter=N);
%mp_assertscope(COMPARE,
  desc=Checking that mf_getvarcount does not leak scope,
  outds=work.test_results
)

%mp_assert(
  iftrue=(%mf_getvarcount(work.all)=5),
  desc=%str(Checking for mixed vars),
  outds=work.test_results
)
%mp_assert(
  iftrue=(%mf_getvarcount(work.all,typefilter=C)=3),
  desc=%str(Checking for char in mixed vars),
  outds=work.test_results
)
%mp_assert(
  iftrue=(%mf_getvarcount(work.all,typefilter=N)=2),
  desc=%str(Checking for num in mixed vars),
  outds=work.test_results
)
%mp_assert(
  iftrue=(%mf_getvarcount(work.nums,typefilter=c)=0),
  desc=%str(Checking for char in num vars),
  outds=work.test_results
)
%mp_assert(
  iftrue=(%mf_getvarcount(work.chars,typefilter=N)=0),
  desc=%str(Checking for num in char vars),
  outds=work.test_results
)

/* a lowercase filter has to match columns, not only return zero */
%mp_assert(
  iftrue=(%mf_getvarcount(work.all,typefilter=c)=3),
  desc=%str(Checking that the type filter is case insensitive),
  outds=work.test_results
)

/* a dataset that is still open cannot be renamed, so a rename that succeeds
  shows the macro released the dataset it counted */
%put handle check:%mf_getvarcount(work.varcount_handles);

%mp_assert(
  iftrue=(%sysfunc(rename(work.varcount_handles,varcount_released,data))=0),
  desc=Checking that the dataset is released after the count,
  outds=work.test_results
)
