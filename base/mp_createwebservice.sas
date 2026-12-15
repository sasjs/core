/**
  @file mp_createwebservice.sas
  @brief Create a web service in SAS 9, Viya or SASjs Server (legacy)
  @details This is actually a wrapper for mx_createwebservice.sas, remaining
  for legacy purposes.  For new apps, use mx_createwebservice.sas.

  <h4> SAS Macros </h4>
  @li mx_createwebservice.sas

  @param [in,out] path= (HOME) The full folder path where the service will be
    created
  @param [in,out] name= (initService) Service name.  Avoid spaces.
  @param [in] precode= () Space separated list of filerefs, pointing to the code
    that needs to be attached to the beginning of the service (optional)
  @param [in] code= (ft15f001) Space separated fileref(s) of the actual code to
    be added
  @param [in] desc= (This service was created by the mp_createwebservice macro)
    The description of the service
  @param [in] replace= (YES) Select YES to replace any existing service in that
    location
  @param [in] mdebug= (0) Set to 1 to show debug messages in the log

  @version 9.2
  @author Allan Bowe
**/

%macro mp_createwebservice(path=HOME
    ,name=initService
    ,precode=
    ,code=ft15f001
    ,desc=This service was created by the mp_createwebservice macro
    ,replace=YES
    ,mdebug=0
)/*/STORE SOURCE*/;

  %mx_createwebservice(path=&path
    ,name=&name
    ,precode=&precode
    ,code=&code
    ,desc=&desc
    ,replace=&replace
    ,mdebug=&mdebug
  )

%mend mp_createwebservice;
