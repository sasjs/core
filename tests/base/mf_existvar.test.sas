/**
  @file
  @brief Testing mf_existvar macro

  <h4> SAS Macros </h4>
  @li mf_existvar.sas
  @li mp_assert.sas
  @li mp_assertscope.sas

**/

data work.existvar_order;
  length var_a 8 var_b $4 var_c 8;
  call missing(of _all_);
  output;
run;

data work.existvar_handles;
  x=1;
run;

/* caller variables that share a name with the macro's locals must survive the
  call - a local that loses its declaration overwrites them instead */
%let dsid=keep me;
%let rc=keep me;

%mp_assertscope(SNAPSHOT)
%put scope check:%mf_existvar(work.existvar_order,var_a);
%mp_assertscope(COMPARE,
  desc=Checking that mf_existvar does not leak scope,
  outds=work.test_results
)

%mp_assert(
  iftrue=(%mf_existvar(sashelp.class,age)>0),
  desc=Checking existing var exists
)

%mp_assert(
  iftrue=(%mf_existvar(sashelp.class,isjustanumber)=0),
  desc=Checking non existing var does not exist
)

/* the return value is the position of the variable, not just a flag */
%mp_assert(
  iftrue=(%mf_existvar(work.existvar_order,var_c)=3),
  desc=Checking that the position of the variable is returned,
  outds=work.test_results
)

%mp_assert(
  iftrue=(%mf_existvar(work.no_such_dataset,var_a)=0),
  desc=Checking a dataset that cannot be opened returns 0,
  outds=work.test_results
)

data work.lockcheck;
  a=1;
  output;
  stop;
run;

%mp_assert(
  iftrue=(%mf_existvar(work.lockcheck,)=0),
  desc=Checking non-provided var does not exist
)

proc sql;
update work.lockcheck set a=2;

%mp_assert(
  iftrue=(&syscc=0),
  desc=Checking the lock was released,
  outds=work.test_results
)

/* a dataset that is still open cannot be renamed, so a rename that succeeds
  shows the macro released the dataset after looking the variable up */
%put handle check:%mf_existvar(work.existvar_handles,x);

%mp_assert(
  iftrue=(%sysfunc(rename(work.existvar_handles,existvar_released,data))=0),
  desc=Checking that the dataset is released after a variable lookup,
  outds=work.test_results
)
