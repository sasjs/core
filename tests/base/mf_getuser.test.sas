/**
  @file
  @brief Testing mf_getuser macro

  <h4> SAS Macros </h4>
  @li mf_getuser.sas
  @li mp_assert.sas
  @li mp_assertscope.sas

**/

%mp_assertscope(SNAPSHOT)
%put scope check:%mf_getuser();
%mp_assertscope(COMPARE,
  desc=Checking that mf_getuser does not leak scope,
  outds=work.test_results
)

%mp_assert(
  iftrue=(%length(%mf_getuser())>0),
  desc=Checking that a user is always returned,
  outds=work.test_results
)

/* Check the original session context before introducing test variables. */
%macro getuser_context_test();
  %local actual expected;
  %let actual=%mf_getuser();
  %if %symexist(SYS_COMPUTE_SESSION_OWNER) %then %do;
    %let expected=%superq(SYS_COMPUTE_SESSION_OWNER);
    %mp_assert(
      iftrue=(%superq(actual)=%superq(expected)),
      desc=Compute session owner is returned,
      outds=work.test_results
    )
  %end;
  %else %if %symexist(_metaperson) %then %do;
    %if %length(%superq(_metaperson))=0 %then %let expected=&sysuserid;
    %else %let expected=%scan(%superq(_metaperson),1,@);
    %mp_assert(
      iftrue=(%superq(actual)=%superq(expected)),
      desc=Metadata user or session account is returned,
      outds=work.test_results
    )
  %end;
  %else %if %symexist(_sasjs_username) %then %do;
    %let expected=%superq(_sasjs_username);
    %mp_assert(
      iftrue=(%superq(actual)=%superq(expected)),
      desc=SASjs end user is returned when no owner or metadata user exists,
      outds=work.test_results
    )
    %if %superq(expected) ne &sysuserid %then %do;
      %mp_assert(
        iftrue=(%superq(actual) ne &sysuserid),
        desc=Distinct SASjs end user is preferred over session account,
        outds=work.test_results
      )
    %end;
  %end;
  %else %do;
    %mp_assert(
      iftrue=(%superq(actual)=&sysuserid),
      desc=Session account is returned when no end user exists,
      outds=work.test_results
    )
  %end;
%mend getuser_context_test;

%getuser_context_test()

%macro getuser_sasjs_test();
  %local _sasjs_username actual expected;
  %let _sasjs_username=forged_getuser_test;
  %let actual=%mf_getuser();
  %if %symexist(SYS_COMPUTE_SESSION_OWNER) %then %do;
    %mp_assert(
      iftrue=(%superq(actual)=%superq(SYS_COMPUTE_SESSION_OWNER)),
      desc=Compute owner takes precedence over supplied SASjs username,
      outds=work.test_results
    )
  %end;
  %else %if %symexist(_metaperson) %then %do;
    %if %length(%superq(_metaperson))=0 %then %let expected=&sysuserid;
    %else %let expected=%scan(%superq(_metaperson),1,@);
    %mp_assert(
      iftrue=(%superq(actual)=%superq(expected)),
      desc=Metadata user takes precedence over supplied SASjs username,
      outds=work.test_results
    )
  %end;
  %else %do;
    %mp_assert(
      iftrue=(%superq(actual)=forged_getuser_test),
      desc=SASjs username is used when no owner or metadata user exists,
      outds=work.test_results
    )
  %end;
%mend getuser_sasjs_test;

%getuser_sasjs_test()

/* A writable owner on non-Viya tests lookup order, not owner integrity. */
%macro getuser_simulated_owner_test();
  %local SYS_COMPUTE_SESSION_OWNER _metaperson _sasjs_username actual;
  %let SYS_COMPUTE_SESSION_OWNER=simulated_owner;
  %let _metaperson=metadata_user@domain;
  %let _sasjs_username=forged_getuser_test;
  %let actual=%mf_getuser();
  %mp_assert(
    iftrue=(%superq(actual)=simulated_owner),
    desc=Visible compute owner takes precedence over metadata and SASjs users,
    outds=work.test_results
  )
%mend getuser_simulated_owner_test;

%macro getuser_run_simulated_test();
  %if not %symexist(SYS_COMPUTE_SESSION_OWNER) %then %do;
    %getuser_simulated_owner_test()
  %end;
%mend getuser_run_simulated_test;

%getuser_run_simulated_test()

/* These cases need a session without a visible compute owner. */
%macro getuser_metadata_test();
  %local _metaperson _sasjs_username actual;
  %let _sasjs_username=sasjs_user;
  %let _metaperson=metadata_user@domain;
  %let actual=%mf_getuser();
  %mp_assert(
    iftrue=(%superq(actual)=metadata_user),
    desc=Metadata user takes precedence and domain is stripped,
    outds=work.test_results
  )
  %let _metaperson=;
  %let actual=%mf_getuser();
  %mp_assert(
    iftrue=(%superq(actual)=&sysuserid),
    desc=Empty metadata user falls back to sysuserid not SASjs username,
    outds=work.test_results
  )
%mend getuser_metadata_test;

%macro getuser_run_metadata_test();
  %if not %symexist(SYS_COMPUTE_SESSION_OWNER) %then %do;
    %getuser_metadata_test()
  %end;
%mend getuser_run_metadata_test;

%getuser_run_metadata_test()
