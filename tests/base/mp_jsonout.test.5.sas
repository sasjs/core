/**
  @file
  @brief Test short values in a maximum-length character variable

  <h4> SAS Macros </h4>
  @li mp_jsonout.sas
  @li mp_assert.sas
  @li mp_assertscope.sas

**/

data work.wide;
  length x $32767;
  x='short value'; output;
  x='  quote " slash \ '!!'1618'x; output;
run;
filename wideref temp;
%mp_assertscope(SNAPSHOT)
%mp_jsonout(OPEN,jref=wideref)
%mp_jsonout(OBJ,work.wide,jref=wideref,fmt=N,dslabel=wide)
%mp_jsonout(CLOSE,jref=wideref)
%mp_assertscope(COMPARE,
  desc=mp_jsonout does not leak macro variables for wide columns,
  outds=work.test_results
)
libname widejson JSON fileref=wideref;
%mp_assert(
  iftrue=(%sysfunc(libref(widejson))=0),
  desc=Short values in wide column produce valid JSON,
  outds=work.test_results
)
proc compare base=work.wide compare=widejson.wide(keep=x);
quit;
%let sysinfo_masked=%sysfunc(band(&sysinfo,64+128+4096+32768));
%mp_assert(
  iftrue=(&sysinfo_masked=0),
  desc=Short values in wide column round trip,
  outds=work.test_results
)
