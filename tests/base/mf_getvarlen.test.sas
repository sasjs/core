/**
  @file
  @brief Testing mf_getvarlen macro

  <h4> SAS Macros </h4>
  @li mf_getvarlen.sas
  @li mp_assert.sas
  @li mp_assertscope.sas

**/

data work.varlen_test;
  length charvar $5 numvar 8;
  charvar='hello';
  numvar=1;
  output;
run;

%mp_assertscope(SNAPSHOT)
%put scope check:%mf_getvarlen(work.varlen_test,charvar);
%mp_assertscope(COMPARE,
  desc=Checking that mf_getvarlen does not leak scope,
  outds=work.test_results
)

%mp_assert(
  iftrue=(%mf_getvarlen(work.varlen_test,charvar)=5),
  desc=Checking the length of a character variable is returned,
  outds=work.test_results
)

%mp_assert(
  iftrue=(%mf_getvarlen(work.varlen_test,numvar)=8),
  desc=Checking the length of a numeric variable is 8,
  outds=work.test_results
)

%mp_assert(
  iftrue=(%length(%mf_getvarlen(work.varlen_test,nosuchvar))=1),
  desc=Checking a variable that does not exist returns a blank,
  outds=work.test_results
)

%mp_assert(
  iftrue=("%mf_getvarlen(work.varlen_test,nosuchvar)"=" "),
  desc=Checking the missing variable result is a blank character,
  outds=work.test_results
)

/* Renaming requires all handles opened by the missing-column calls to close. */
%let rename_rc=%sysfunc(rename(work.varlen_test,varlen_released,data));
%mp_assert(
  iftrue=(&rename_rc=0 and %sysfunc(exist(work.varlen_released))=1
    and %sysfunc(exist(work.varlen_test))=0),
  desc=Checking the missing variable call releases the dataset,
  outds=work.test_results
)

data work.varlen_handle;
  x=1;
run;
%mp_assert(
  iftrue=(%mf_getvarlen(work.varlen_handle,x)=8),
  desc=Checking the handle fixture was opened successfully,
  outds=work.test_results
)
%let rename_rc=%sysfunc(rename(work.varlen_handle,varlen_closed,data));
%mp_assert(
  iftrue=(&rename_rc=0 and %sysfunc(exist(work.varlen_closed))=1
    and %sysfunc(exist(work.varlen_handle))=0),
  desc=Checking the existing variable call releases the dataset,
  outds=work.test_results
)

%mp_assert(
  iftrue=(&syscc=0),
  desc=Checking for errors before the unavailable dataset test,
  outds=work.test_results
)

%mp_assert(
  iftrue=(%length(%mf_getvarlen(work.no_such_dataset,charvar))=0),
  desc=Checking a dataset that cannot be opened returns nothing,
  outds=work.test_results
)
%let syscc=0;
