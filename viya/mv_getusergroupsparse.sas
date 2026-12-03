/**
  @file
  @brief Parse a Viya user memberships response into the documented model
  @details Internal helper shared by mv_getusergroups and its fixture tests.

  @param [in] fref Fileref containing the response body
  @param [in] status HTTP status (200 or 404)
  @param [out] outds Output dataset

  <h4> SAS Macros </h4>
  @li mf_getuniquelibref.sas
  @li mf_getuniquename.sas

  @version VIYA V.03.04
  @author SASjs
**/
%macro mv_getusergroupsparse(fref,status=,outds=);
  %local libref model hasitems;
  %let model=%mf_getuniquename();
  %let hasitems=0;
  data work.&model;
    length version 8 id $256 implicit 8 name $256 providerId $32;
    call missing(of _all_);
    stop;
  run;
  %if &status=200 %then %do;
    %let libref=%mf_getuniquelibref();
    libname &libref JSON fileref=&fref;
    %let hasitems=%sysfunc(exist(&libref..items));
  %end;
  data &outds(keep=version id implicit name providerId);
    set work.&model
      %if &hasitems %then %do;
        &libref..items
      %end;
    ;
    if not missing(name);
  run;
  %if &status=200 %then %do;
    libname &libref clear;
  %end;
  proc datasets lib=work nolist;
    delete &model;
  quit;
%mend mv_getusergroupsparse;
