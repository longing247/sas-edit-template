/*
 * Aggregate status variables for both rules; any N wins within a record.
 * Rule 1: consecutive unique visits with any 'N' within SUBJECT, all input datasets.
 * Rule 2: at least 40% combined 'N' visits per subject, N wins across records within visit.
 * Inputs: CPDRV.x<dataset>; ordered by SUBJECT FolderSeq for Rule 1.
 * SUBJECT is assumed character; EDIT must be an assigned output libref.
 * Distinct EDIT1/EDIT2 names produce separate outputs; blank or identical EDIT2 stacks both rules into EDIT1.
 */
%macro pd_no_edit(p_ds=, edit=, edit1=, edit2=);
    %local n_all i ds ds_prefix varlist nvars list1 list2 combined_output;

    %let n_all=%sysfunc(countw(%superq(p_ds)));
    %if %length(%superq(edit1)) = 0 %then %do;
        %put ERROR: EDIT1 must be specified.;
        %return;
    %end;
    %let combined_output=0;
    %if %length(%superq(edit2)) = 0 %then %let combined_output=1;
    %else %if %upcase(&edit1) = %upcase(&edit2) %then %let combined_output=1;

    %let list1=;
    %let list2=;

    %if &n_all = 0 %then %do;
        %put ERROR: Procedure dataset list is empty.;
        %return;
    %end;

    %do i=1 %to &n_all;
        %let ds=%scan(&p_ds, &i);
        %let ds_prefix=%scan(&ds, 1, _);
        %let varlist=;

        %if not %sysfunc(exist(cpdrv.x&ds)) %then %do;
            %put ERROR: Missing dataset cpdrv.x&ds..;
            %return;
        %end;

        proc contents data=cpdrv.x&ds
            out=_pd_vars(keep=name type varnum) noprint;
        run;

        proc sql noprint;
            select name into :varlist separated by ' '
            from _pd_vars
            where type=2
              and prxmatch("/^&ds_prefix.STAT(_.*)?_STD$/i", strip(name)) > 0
            order by varnum;
        quit;

        %let nvars=%sysfunc(countw(&varlist));
        %if &nvars = 0 %then %do;
            %put NOTE: No matching status variables in &ds..;
        %end;
        %else %do;
            proc sort data=cpdrv.x&ds out=_pd_sorted;
                by SUBJECT FolderSeq;
            run;

            /* Any N wins across status variables on the current record. */
            data _pd_sorted;
                set _pd_sorted;
                length combined_stat $1;
                array stats {*} &varlist;
                combined_stat='';
                do _idx=1 to dim(stats);
                    if upcase(strip(stats[_idx]))='Y' then combined_stat='Y';
                    if upcase(strip(stats[_idx]))='N' then do;
                        combined_stat='N';
                        leave;
                    end;
                end;
                drop _idx;
            run;

            /* Deduplicate visits before both rules; N takes priority. */
            data _pd_sorted;
                set _pd_sorted;
                _priority=(combined_stat='N')*2+(combined_stat='Y');
            run;

            proc sort data=_pd_sorted out=_pd_visit_&i;
                by SUBJECT InstanceName descending _priority FolderSeq;
            run;

            data _pd_visit_&i;
                set _pd_visit_&i;
                by SUBJECT InstanceName;
                if first.InstanceName;
                drop _priority;
            run;

            proc sort data=_pd_visit_&i out=_pd_sorted;
                by SUBJECT FolderSeq;
            run;

            data _pd_e1_&i;
                set _pd_sorted;
                by SUBJECT FolderSeq;
                length source_ds $32 variable $32 value $200 rule $40
                       prev_status $1 querytxt $1000;
                retain prev_status;
                if first.SUBJECT then call missing(prev_status);
                if combined_stat='N' and prev_status='N' then do;
                    source_ds="&ds";
                    variable='combined_stat';
                    value=combined_stat;
                    rule='CONSECUTIVE_N';
                    querytxt=catx(' ',
                        "The required procedure/assessment", DataPageName,
                        "appears to have either 2 or more consecutive visits reported as 'Not Done', please correct or provide explanation.",
                        "Note to DC: If site confirms the procedures/assessments were not done, provide details to study CTM.");
                    output;
                end;
                prev_status=combined_stat;
                keep source_ds SUBJECT SITENUMBER InstanceName DataPageName RecordPosition FolderSeq variable value rule combined_stat querytxt;
            run;
            %let list1=&list1 _pd_e1_&i;

            proc sql;
                create table _pd_e2_&i as
                select "&ds" as source_ds length=32,
                       SUBJECT, SITENUMBER, InstanceName, DataPageName,
                       RecordPosition, FolderSeq, combined_stat,
                       "combined_stat" as variable length=32,
                       "N_AT_LEAST_40_PERCENT" as rule length=40,
                       count(*) as total,
                       sum(combined_stat='N') as n_count,
                       calculated n_count / calculated total * 100
                           as pct_n
                from _pd_visit_&i
                group by SUBJECT
                having calculated pct_n >= 40;
            quit;
            data _pd_e2_&i;
                set _pd_e2_&i;
                length querytxt $1000;
                querytxt=catx(' ',
                    "The required procedure/assessment", DataPageName,
                    "has more than/equal to 40% of the visits reported as 'Not Done', please correct or provide explanation.",
                    "Note to DC: If site confirms the procedures/assessments were not done, provide details to study CTM.");
            run;
            %let list2=&list2 _pd_e2_&i;
        %end;
    %end;

    /* Combined output stacks findings without deduplication. */
    %if &combined_output %then %do;
        %if %length(%superq(list1)) > 0 %then %do;
            data &edit..&edit1;
                length source_ds $32 SUBJECT $200 InstanceName $200
                       FolderSeq 8 variable $32 value $200 rule $40 querytxt $1000
                       total n_count pct_n 8;
                set &list1 &list2;
            run;
        %end;
        %else %do;
            data &edit..&edit1;
                length source_ds $32 SUBJECT $200 InstanceName $200
                       FolderSeq 8 variable $32 value $200 rule $40 querytxt $1000
                       total n_count pct_n 8;
                stop;
            run;
        %end;
        %return;
    %end;

    %if %length(%superq(list1)) > 0 %then %do;
        data &edit..&edit1;
            set &list1;
        run;
    %end;
    %else %do;
        data &edit..&edit1;
            length source_ds $32 SUBJECT $200 InstanceName $200
                   FolderSeq 8 variable $32 value $200 rule $40 querytxt $1000;
            stop;
        run;
    %end;

    %if %length(%superq(list2)) > 0 %then %do;
        data &edit..&edit2;
            set &list2;
        run;
    %end;
    %else %do;
        data &edit..&edit2;
            length source_ds $32 variable $32 rule $40 querytxt $1000
                   total n_count pct_n 8;
            stop;
        run;
    %end;
%mend pd_no_edit;
