/**
  @file
  @brief Verify overflow failure preserves the JSON stream and cleans up

  <h4> SAS Macros </h4>
  @li mp_jsonout.sas
  @li mp_assert.sas

**/

data work.overflow;
  length x $5461;
  x=repeat('16'x,5460);
run;
data work.good;
  x='before';
run;
filename overref temp;
filename errlog temp;
%mp_jsonout(OPEN,jref=overref)
%mp_jsonout(OBJ,work.good,jref=overref,fmt=N,dslabel=good)
proc sql noprint;
  select count(*) into :before_count trimmed
  from dictionary.tables where libname='WORK';
quit;

/* Capture the deliberate diagnostic separately from the test log. */
%let old_syntaxcheck=%sysfunc(getoption(syntaxcheck));
%let old_obs=%sysfunc(getoption(obs));
proc printto log=errlog new;
run;
%mp_jsonout(OBJ,work.overflow,jref=overref,fmt=N,dslabel=overflow)
%let overflow_syscc=&syscc;
options nosyntaxcheck obs=max;
%let syscc=0;
proc printto;
run;

proc sql noprint;
  select count(*) into :after_count trimmed
  from dictionary.tables where libname='WORK';
quit;
%mp_assert(
  iftrue=(&overflow_syscc=1012),
  desc=Overflow sets SYSCC to 1012,
  outds=work.test_results
)
%mp_assert(
  iftrue=(&before_count=&after_count),
  desc=Overflow does not leave temporary work tables,
  outds=work.test_results
)
%mp_jsonout(CLOSE,jref=overref)
libname overjson JSON fileref=overref;
%mp_assert(
  iftrue=(%sysfunc(libref(overjson))=0),
  desc=JSON stream remains valid after overflow,
  outds=work.test_results
)
%mp_assert(
  iftrue=(%sysfunc(exist(overjson.good))=1 and
    %sysfunc(exist(overjson.overflow))=0),
  desc=Earlier object remains and failed object is absent,
  outds=work.test_results
)
options &old_syntaxcheck obs=&old_obs;
