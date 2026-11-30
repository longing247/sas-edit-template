/* Merge two datasets with unique, nonmissing subject IDs.
   Both datasets must contain subject with matching types.
   Datetime variables must be numeric SAS datetime values.
   Retains all subjects; MAX ignores missing datetimes.
   Output: subject, latest_dtm.
*/
%macro merge_latest_datetime(
    ds1=,
    ds2=,
    out=,
    dtm1=,
    dtm2=
);

    proc sql;
        create table &out as
        select coalesce(a.subject, b.subject) as subject,
               max(a.&dtm1, b.&dtm2)
                   as latest_dtm format=datetime20.
        from &ds1 as a
        full join &ds2 as b
            on a.subject = b.subject;
    quit;

%mend merge_latest_datetime;

/* Example:
%merge_latest_datetime(
    ds1=dataset_a,
    ds2=dataset_b,
    out=want,
    dtm1=start_dtm,
    dtm2=end_dtm
);
*/
