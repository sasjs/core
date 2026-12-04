/**
  @file
  @brief Verify overflow failure and cleanup

  <h4> SAS Macros </h4>
  @li mp_jsonout.sas
  @li mp_assert.sas

**/

data work.overflow;
  length x $5466;
  x='      '!!repeat('16'x,5459);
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
/* The header was already written; overflow leaves incomplete JSON. */
data _null_;
  infile overref lrecl=32767 truncover end=eof;
  input;
  retain good_seen overflow_seen 0;
  if index(_infile_,'"good"') then good_seen=1;
  if index(_infile_,'"overflow"') then overflow_seen=1;
  if eof then do;
    call symputx('good_seen',good_seen,'g');
    call symputx('overflow_seen',overflow_seen,'g');
  end;
run;
%mp_assert(
  iftrue=(&good_seen=1 and &overflow_seen=1),
  desc=Prior output and attempted table header remain on failure,
  outds=work.test_results
)
options &old_syntaxcheck obs=&old_obs;
