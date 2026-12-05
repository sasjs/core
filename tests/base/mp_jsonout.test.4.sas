/**
  @file
  @brief Test JSON escape expansion near the SAS character limit

  <h4> SAS Macros </h4>
  @li mp_jsonout.sas
  @li mp_assert.sas
  @li mp_assertscope.sas

**/

filename webref temp;
data work.demo;
  length x $21835;
  x=' '!!repeat('16'x,5459);
run;
%mp_assertscope(SNAPSHOT)
%mp_jsonout(OPEN,jref=webref)
%mp_jsonout(OBJ,work.demo,jref=webref,fmt=N,dslabel=demo)
%mp_jsonout(CLOSE,jref=webref)
%mp_assertscope(COMPARE,
  desc=mp_jsonout does not leak macro variables for long values,
  outds=work.test_results
)
libname web JSON fileref=webref;
%mp_assert(
  iftrue=(&syscc=0),
  desc=Long control-heavy value produces valid JSON,
  outds=work.test_results
)
proc compare base=work.demo compare=web.demo(keep=x);
quit;
%let sysinfo_masked=%sysfunc(band(&sysinfo,64+128+4096+32768));
%mp_assert(
  iftrue=(&sysinfo_masked=0),
  desc=Long control-heavy value round trips without truncation,
  outds=work.test_results
)
