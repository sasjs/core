/**
  @file
  @brief Testing mf_getuniquelibref macro
  @details To test performance you can also use the following macro:

  <h4> SAS Macros </h4>
  @li mf_getuniquelibref.sas
  @li mf_getuniquename.sas
  @li mp_assert.sas
  @li mp_assertscope.sas

**/

/* check valid libs */
%mp_assertscope(SNAPSHOT)
%let libshort=%mf_getuniquelibref(prefix=lib);
%mp_assertscope(COMPARE,ignorelist=LIBSHORT)
libname &libshort (work);
%mp_assert(
  iftrue=(&syscc=0),
  desc=Checking for valid libref &libshort,
  outds=work.test_results
)

%let lib7=%mf_getuniquelibref(prefix=libref7);
libname &lib7 (work);
%mp_assert(
  iftrue=(&syscc=0),
  desc=Checking for valid libref &lib7,
  outds=work.test_results
)


/* Exercise consecutive candidates without disturbing existing librefs. */
%macro test_candidates();
  %local prefix i rc candidate clear attempt owned safe;
  %let clear=0;
  %let owned=0;
  %let safe=1;
  %do attempt=1 %to 100;
    %let prefix=%substr(%mf_getuniquename(prefix=L),1,7);
    %let clear=1;
    %do i=0 %to 9;
      %if %sysfunc(libref(&prefix&i))=0 %then %let clear=0;
    %end;
    %if &clear=1 %then %goto prefix_found;
  %end;
  %prefix_found:
  %mp_assert(
    iftrue=(&clear=1),
    desc=Found an unused seven character prefix,
    outds=work.test_results
  )
  %if &clear=0 %then %return;

  %mp_assertscope(SNAPSHOT,scope=TEST_CANDIDATES)
  %let candidate=%mf_getuniquelibref(prefix=&prefix);
  %mp_assertscope(COMPARE,scope=TEST_CANDIDATES,ignorelist=CANDIDATE,
    desc=Candidate search does not leak scope
  )
  %mp_assert(
    iftrue=(%upcase(&candidate)=%upcase(&prefix.0)),
    desc=First free candidate is suffix 0,
    outds=work.test_results
  )

  /* Assign only checked, unassigned refs; remember exactly what we own. */
  %do i=0 %to 8;
    %if %sysfunc(libref(&prefix&i))=0 %then %do;
      %mp_assert(iftrue=(1=0),
        desc=Fixture candidate &i was unexpectedly assigned,
        outds=work.test_results
      )
      %goto cleanup;
    %end;
    libname &prefix&i (work);
    %let rc=&syslibrc;
    %if %sysfunc(libref(&prefix&i))=0 %then %let owned=%eval(&owned+1);
    %if &rc ne 0 %then %do;
      %mp_assert(iftrue=(1=0),
        desc=Fixture assignment failed for candidate &i,
        outds=work.test_results
      )
      %goto cleanup;
    %end;

    %if &i=0 or &i=2 or &i=7 %then %do;
      %let candidate=%mf_getuniquelibref(prefix=&prefix);
      %if &i=0 %then %do;
        %mp_assert(
          iftrue=(%upcase(&candidate)=%upcase(&prefix.1)),
          desc=First free candidate is suffix 1 when 0 is occupied,
          outds=work.test_results
        )
        %if %upcase(&candidate) ne %upcase(&prefix.1) %then %let safe=0;
      %end;
      %else %if &i=2 %then %do;
        %mp_assert(
          iftrue=(%upcase(&candidate)=%upcase(&prefix.3)),
          desc=First free candidate is suffix 3 when 0 to 2 are occupied,
          outds=work.test_results
        )
        %if %upcase(&candidate) ne %upcase(&prefix.3) %then %let safe=0;
      %end;
      %else %do;
        %mp_assert(
          iftrue=(%upcase(&candidate)=%upcase(&prefix.8)),
          desc=Candidate 8 is found near the seven character prefix limit,
          outds=work.test_results
        )
        %if %upcase(&candidate) ne %upcase(&prefix.8) %then %let safe=0;
      %end;
    %end;
  %end;

  /* Skip this call if earlier checks indicate a skipped-candidate defect. */
  %if &safe=1 %then %do;
    %let candidate=%mf_getuniquelibref(prefix=&prefix);
    %mp_assert(
      iftrue=(%upcase(&candidate)=%upcase(&prefix.9)),
      desc=Last available suffix 9 is found before exhaustion,
      outds=work.test_results
    )
  %end;

  %cleanup:
  %do i=0 %to %eval(&owned-1);
    %let rc=%sysfunc(libname(&prefix&i));
    %if &rc ne 0 %then %do;
      %mp_assert(iftrue=(1=0),
        desc=Fixture cleanup failed for candidate &i,
        outds=work.test_results
      )
    %end;
  %end;
%mend test_candidates;

%test_candidates()

/* check for invalid libs */

%let lib8=%mf_getuniquelibref(prefix=lib8char);
%mp_assert(
  iftrue=(&lib8=0),
  desc=Invalid prefix (8 chars),
  outds=work.test_results
)

%let liblong=%mf_getuniquelibref(prefix=invalidlib);
%mp_assert(
  iftrue=(&liblong=0),
  desc=Checking for invalid libref (long),
  outds=work.test_results
)

%let badlib=%mf_getuniquelibref(prefix=8adlib);
%mp_assert(
  iftrue=(&badlib=0),
  desc=Checking for invalid libref (8adlib),
  outds=work.test_results
)
