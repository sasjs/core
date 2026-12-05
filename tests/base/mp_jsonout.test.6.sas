/**
  @file
  @brief Verify long plain values do not trigger an overflow abort

  <h4> SAS Macros </h4>
  @li mp_jsonout.sas
  @li mp_assert.sas

**/

data work.longplain;
  length x $32767;
  x=repeat('a',32765);
run;
filename longref temp;
filename errlog temp;
%mp_jsonout(OPEN,jref=longref)
%let old_syntaxcheck=%sysfunc(getoption(syntaxcheck));
%let old_obs=%sysfunc(getoption(obs));
proc printto log=errlog new;
run;
%mp_jsonout(OBJ,work.longplain,jref=longref,fmt=N)
%let long_syscc=&syscc;
options nosyntaxcheck obs=max;
%let syscc=0;
proc printto;
run;
%mp_assert(
  iftrue=(&long_syscc=0),
  desc=Long plain value does not trigger an overflow abort,
  outds=work.test_results
)
options &old_syntaxcheck obs=&old_obs;
