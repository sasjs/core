/**
  @file
  @brief Testing mp_jsonout.sas macro with non-standard chars

  <h4> SAS Macros </h4>
  @li mp_jsonout.sas
  @li mp_assert.sas
  @li mp_assertscope.sas

**/

filename webref temp;

data demo(drop=code);
  length x $100;
  do x='"','0A'x,'0D'x,'09'x,'00'x,'0E'x,'0F'x,'01'x,'02'x,'10'x,'11'x,'\';
    output;
  end;
  /* Every JSON control character, surrounded by ordinary characters. */
  do code=0 to 31;
    x='a'!!byte(code)!!'z';
    output;
  end;
  /* Controls together with characters that also need escaping. */
  x='  "a'!!'1618'x!!'\z"'; output;
  /* Exercise both gated control groups in the same value. */
  x='\"'!!'090A0D001618031F'x!!'"\'; output;
  x='a'!!'0016031F'x!!'z'; output;
  /* Control-heavy data needs a wider source column for JSON escaping. */
  x=repeat('16'x,19); output;
  /* embedded quote variants */
  x='say "hi" there'; output;
  x='"fully quoted"'; output;
  x='back\slash'; output;
  x='quote and back\"slash'; output;
  /* leading / trailing blank variants */
  x='  leading blanks'; output;
  x='  "leading blanks and quotes"'; output;
  x='trailing blanks  '; output;
  x='  both  '; output;
run;
%mp_assertscope(SNAPSHOT)
%mp_jsonout(OPEN,jref=webref)
%mp_jsonout(OBJ,demo,jref=webref)
%mp_jsonout(CLOSE,jref=webref)
%mp_assertscope(COMPARE,
  desc=mp_jsonout does not leak macro variables,
  outds=work.test_results
)

data _null_;
  infile webref;
  input;
  putlog _infile_;
run;

libname web JSON fileref=webref;

%mp_assert(
  iftrue=(&syscc=0),
  desc=Checking for the failure condition with special chars export,
  outds=work.test_results
)

/*
data _null_;
  set work.demo (in=start) web.demo (in=end);
  put (_all_)(=);
run;
proc sql;
describe table work.demo;
describe table web.demo;
*/

proc compare base=work.demo compare=web.demo(keep=x);
quit;

/* sysinfo is a bitmask - keep only data-related bits, ie:
  64    Base data set has observation not in comparison
  128   Comparison data set has observation not in base
  4096  A value comparison was unequal
  32768 Number of observations differ
  Attribute diffs (eg 16 - variable length) are ignored, as a JSON
  round trip will not preserve lengths/formats/labels.
*/
/* SYSINFO is read only, so store the masked value in a new variable */
%let sysinfo_masked=%sysfunc(band(&sysinfo, 64+128+4096+32768));

%mp_assert(
  iftrue=(&sysinfo_masked=0),
  desc=Returned json is identical to input table for all special chars,
  outds=work.test_results
)

/* Exercise the unformatted path used by the server webout wrapper. */
filename rawref temp;
%mp_jsonout(OPEN,jref=rawref)
%mp_jsonout(OBJ,demo,jref=rawref,fmt=N)
%mp_jsonout(CLOSE,jref=rawref)
libname webraw JSON fileref=rawref;
%mp_assert(
  iftrue=(&syscc=0),
  desc=Unformatted output is valid JSON,
  outds=work.test_results
)
proc compare base=work.demo compare=webraw.demo(keep=x);
quit;
%let sysinfo_masked=%sysfunc(band(&sysinfo, 64+128+4096+32768));
%mp_assert(
  iftrue=(&sysinfo_masked=0),
  desc=Unformatted control character values round trip,
  outds=work.test_results
)
