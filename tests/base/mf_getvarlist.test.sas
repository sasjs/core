/**
  @file
  @brief Testing mf_getvarlist macro

  <h4> SAS Macros </h4>
  @li mf_getvarlist.sas
  @li mp_assert.sas
  @li mp_assertscope.sas

  @details Some of the expected values contain commas and quotes, so they are
    compared in a data step rather than through %EVAL.

**/

/* caller variables with the same names as the macro's locals must survive the
  call - if a local loses its declaration, the macro overwrites these instead
  of failing, which is the kind of bug that only shows up in a caller */
%let outvar=keep me;
%let var=keep me;

%mp_assertscope(SNAPSHOT)
%put scope check:%mf_getvarlist(sashelp.class);
%mp_assertscope(COMPARE,
  desc=Checking that mf_getvarlist does not leak scope,
  outds=work.test_results
)

%let v_default=%mf_getvarlist(sashelp.class);
%let v_dlm=%mf_getvarlist(sashelp.class,dlm=X);
%let v_double=%mf_getvarlist(sashelp.class,dlm=%str(,),quote=double);
%let v_single=%mf_getvarlist(sashelp.class,dlm=%str(,),quote=single);
%let v_num=%mf_getvarlist(sashelp.class,typefilter=N);
%let v_char=%mf_getvarlist(sashelp.class,typefilter=C);
%let v_missing=%mf_getvarlist(work.no_such_dataset);

data work.varlist_check;
  length case $10 actual expect $256;
  case='default';
  actual="%superq(v_default)";
  expect='Name Sex Age Height Weight';
  output;
  case='dlm';
  actual="%superq(v_dlm)";
  expect='NameXSexXAgeXHeightXWeight';
  output;
  case='double';
  actual="%superq(v_double)";
  expect='"Name","Sex","Age","Height","Weight"';
  output;
  case='single';
  actual="%superq(v_single)";
  expect="'Name','Sex','Age','Height','Weight'";
  output;
  case='numeric';
  actual="%superq(v_num)";
  expect='Age Height Weight';
  output;
  case='character';
  actual="%superq(v_char)";
  expect='Name Sex';
  output;
  case='missing';
  actual="%superq(v_missing)";
  expect='';
  output;
run;

proc sql noprint;
  select count(*) into: n_checked from work.varlist_check;
  select count(*) into: n_bad from work.varlist_check where actual ne expect;
quit;

%mp_assert(
  iftrue=(&n_checked=7),
  desc=Checking that all seven variable lists were compared,
  outds=work.test_results
)

%mp_assert(
  iftrue=(&n_bad=0),
  desc=Checking each variable list against the columns it should return,
  outds=work.test_results
)
