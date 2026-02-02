#!/bin/bash
#title          : eod_monitoring.sh
#description    : Script to monitor EOD process
#author		 	: Nizil
#version        : 0.1    
#usage		 	: bash eod_monitoring.sh
#notes          : Install Vim or putty to use this script.
#bash_version   : 4.4.20(1)-release/${BASH_V

. /cortex/anb/scripts/monitoring_scripts/set_env_config.sh
. /cortex/anb/scripts/monitoring_scripts/setdb_env.sh
. /cortex/anb/scripts/sftp_scripts/load_sftp_setup.sh

declare -a non_eod_scripts_array=("authload.pl")
declare -a eod_scripts_array=("authload.pl" "embossandfee.pl" "autheod.pl" "ccs_eod.pl" "reports_eod.pl" "vcfeod.pl")
eod_process_array=()
m_time_process_array=()

label_time="TIME"
label_fatal="FATAL"
label_success="SUCCESS"
label_START=":::>"
label_END="_END"
label_REMARKS="_REMARKS"
label_SUCCESS_FAIL_ENTRY="_LOG_ENTRY|"
lable_running="Running"
lable_not_started="not_started"
keyword_FATAL="FATAL"
keyword_FAILED="FAILED"
keyword_NOT_STARTED="not started"
keyword_failed_ignored="Fatal error ignored"
keyword_success_with_errors="Successfully completed with FATAL error"
keyword_success_without_errors="Successfully completed"
keyword_SUCCESSFUL="SUCCESSFUL"
check_arcdbg_proc="feeprocessor:ANB_END:::>SUCCESS"
process_list_body=""
finished_file_name=""
REMARKS="Process completed successfully"

final_mail_array=()

script_dir="/cortex/anb/scripts/"
ctx_tmp_dir="/cortex/anb/tmp/"
executing_action="Executing Action"
finished_file_pattern="CTX.EOD.STAT_*.finished"
stmt_runuing=".stmt.`date "+%Y%m%d"`"
ctx_sys_date=$(sysdate)
pre_ctx_sys_date=$(date -d "${ctx_sys_date} -1 day" +%Y%m%d)
pre_ctx_sys_dt_mon=$(date -d "${ctx_sys_date} -1 day" +%d%m)
emb_ctx_sys_date=$(date -d "${ctx_sys_date:0:4}-${ctx_sys_date:4:2}-${ctx_sys_date:6:2} - 1 day" +"%d-%b-%y")

current_date="$(date +"%Y%m%d")"
report_date="$(date +"%d-%B-%Y")"
current_process=""
arcdbg_dir=/cortex/anb/arcdbg/${ctx_sys_date:4}/0000/
EOD_REPORT_CARD_DIR="/ctxdata/anb/app_monitoring/spool/"
STATUS_FILE=/ctxdata/anb/app_monitoring/spool/$(sysdate)".done"

spool_dir="/ctxdata/anb/app_monitoring/spool/"
alert_dir="/ctxdata/anb/app_monitoring/alerts"
EOD_MON_BASE_FILE="CTX.EOD.STAT"
EOD_STATUS_TMP_FILE="CTX.EOD.STAT*"
EOD_MON_FILE=$spool_dir$EOD_MON_BASE_FILE
ext_runnning=".running"
ext_finished=".finished"
ext_failed=".failed"
ext_not_started=".notstarted"
#0-disabled 1-Enbaled
is_stmt_enabled=1
EOD_START_LABEL="END_OF_CYCLE_STARTED"

current_month=$(date +%m)
current_day=$(date +%d)
eoc_SAR_stmt_date=`date "+%Y%m05"`
eoc_GBP_stmt_date=`date "+%Y%m25"`
last_day_of_month=$(date -d "${ctx_sys_date} -1 day" +%d)
eoc_CORP_stmt_date=$(date -d "${ctx_sys_date} -1 day" +%Y%m%d)

batchconfig_file=/cortex/anb/java/cortex-core-batch-stmt/config/batchconfig.properties
stmt_java_process_dir=/cortex/anb/java/cortex-core-batch-stmt
split_merge_dir=/ctxdata/anb/split-merge/merger/out/fdi

start_pattern="actions = "
end_pattern=");"
eoc_process_name="eoc:ANB"
sale_fursan_name="saleFursan:ANB"
emboss_close_batch_pname="authload_check_flag"

sub_start_pattern="actions = "
sub_end_pattern=");"
sub_end_return_pattern="return"

i=0
excl_process_array=("prepare_FDI_last_files" "prepare_FDI_empty_files")
excl_failed_process_array=("VCFEOD-expvcf:ANB")

emboss_report_sql="SELECT count(*)||'|'||PRODUCT_CODE||'|'||ERROR_CODE||'|'||crdproduct.DESCR 
 FROM Batch_Process 
 join crdproduct on Batch_Process.PRODUCT_CODE = crdproduct.CRDPRODUCT
 WHERE trunc(PROCESSING_DATE) = to_date('$emb_ctx_sys_date', 'DD-MM-YY') 
 GROUP BY PRODUCT_CODE,ERROR_CODE,crdproduct.DESCR"

failed_emboss_sql="SELECT 'Failed_emboss'||'|'||CARD_NO||'|'|| ERROR_DESCRIPTION 
 FROM Batch_Process 
  WHERE trunc(PROCESSING_DATE) = to_date('$emb_ctx_sys_date', 'DD-MM-YY') 
 and ERROR_CODE !='000' and trim(ERROR_DESCRIPTION) is not null "
 
settlement_report_sql="SELECT IMPORT_CTRL.FILENAME||'|'||IMPORT_CTRL.TOTAL_SRC_AMOUNT||'|'||IMPORT_CTRL.CURRENT_TRANSXN||'|'||IMPORT_CTRL.ORIGINATOR_LITERAL
 FROM IMPORT_CTRL 
 WHERE trunc(IMPORT_CTRL.IMPORT_DATE) = to_date('$emb_ctx_sys_date', 'DD-MM-YY')" 

function logInfo
{
    echo "`date +%Y-%m-%d@%H:%M:%S` : eod_monitoring.sh : $1" >> $MON_DEBUG_LOG
}


function get_current_datetime 
{
  date +"%d-%m-%Y %H:%M:%S.%3N"
}

function embossing_settlemet_status
{
if ! grep -q -e "embossing_file_auth_load{" -e  "embossing_file_auth_load}" $EOD_MON_FILE 
then
ctx_db_connect_str="$ORACLE_USERNAME/$ORACLE_PASSWORD@$ORACLE_HOST:$ORACLE_PORT/$ORACLE_DATABASE "
printf "\n" >> $EOD_MON_FILE
echo "embossing_file_auth_load{" >>$EOD_MON_FILE
while read emb_settle_line
do
if [[ -n $emb_settle_line ]]
then
	echo "$emb_settle_line" >> $EOD_MON_FILE
fi
done < <(sqlplus -s $ctx_db_connect_str <<EOF
set pagesize 0 
set feedback off
set head off
set line 2024
set pages 9999
SET SERVEROUTPUT ON;
$emboss_report_sql;
$settlement_report_sql;
$failed_emboss_sql;
EOF
)
echo "embossing_file_auth_load}" >>$EOD_MON_FILE
fi
}

function move_eod_mon_file
{
	sftp_app_support_dir="/cortexfiles/app_support"
	source_file=$1
	desti_file=$2
	mv $source_file $desti_file
	echo "transferring the file to fsho $sftp_app_support_dir"
	#sftp the file for the node eod dashbaord
	cd $EOD_REPORT_CARD_DIR
	da_file_name=$(ls -1 CTX.EOD.STAT*)
	sftp $SFTP_USERNAME@$SFTP_HOST <<FSHOVIEW
cd $sftp_app_support_dir
rm CTX.EOD.STAT*
put -r $da_file_name
bye
FSHOVIEW
}

convert_log_datetime() {
   input_string=$1
  timestamp=${input_string#*[}
  timestamp=${timestamp%]*}
  if [ -z "$timestamp" ] || [ ${#timestamp} -ne 15 ]; then
    echo "0"
    return
  fi
  year=${timestamp:0:4}
  month=${timestamp:4:2}
  day=${timestamp:6:2}
  hour=${timestamp:9:2}
  minute=${timestamp:11:2}
  second=${timestamp:13:2} # Since seconds aren't provided
  millisecond="$2" # Default milliseconds
  date_string=$(date -d "$year-$month-$day $hour:$minute:$second" "+%d-%m-%Y %H:%M:%S")
  echo "$date_string.$millisecond"
}

function write_to_report () {
	#print the header 
	if [ ! -f $EOD_MON_FILE ]
	then
		printf "*=========================================================================*\n">> $EOD_MON_FILE
		printf "*                                                                         *\n">> $EOD_MON_FILE
		printf "*                        END OF DAY PROCESS STATUS                   	  *\n">> $EOD_MON_FILE
		printf "*                        DATE : $report_date                             *\n">> $EOD_MON_FILE
		printf "*                                                                         *\n">> $EOD_MON_FILE
		printf "*=========================================================================*\n">> $EOD_MON_FILE
	fi 
	
	if [ "$#" -eq 2 ]; then
		printf "$1$label_START$2 \n" >> $EOD_MON_FILE
	elif [ "$#" -eq 3 ]; then
		printf "%10s%s\n" "$1  $2  $3" >> $EOD_MON_FILE
	else
		printf "%-10s" " " >> $EOD_MON_FILE
		printf "%-10s\n" "$1" >> $EOD_MON_FILE
	fi
}

function log_alert() {
	v_log_name=$1
	v_log_process=$2
	v_failed_process_rep_str=$4
	
	if [[ $5 == $ALERT_CRITICAL ]];then
		fail_threshold_cnt=$(ck_critical_threshold "$v_log_process")
		if [[ $fail_threshold_cnt == "1" ]];then
			printf "$ALERT_CRITICAL Cortex End Of Day Process [$v_log_process] $3 \n" >> $EOD_ALERT_FILE
		else 
			printf "$ALERT_FATAL Cortex End Of Day Process [$v_log_process] $3 \n" >> $EOD_ALERT_FILE
		fi
	else 
		printf "WARNING EOD process [$2] failed \n" >> $EOD_ALERT_FILE
	fi
}

function ck_critical_threshold
{
	v_log_process=$1
	last_five_alerts=$(tail -n 6 "$EOD_ALERT_FILE")
	if [[ $(echo "$last_five_alerts" | wc -l) -eq 5 && $(echo "$last_five_alerts" | uniq | wc -l) -eq 1 ]]; then
		echo "1"
	fi
}

function populate_fursan_failed
{
	echo "fursan_failure{" >>$EOD_MON_FILE
	fursan_log=CORTEX-CORE-FURSAN-BATCH
	n_log_file=${ctx_tmp_dir}${fursan_log}
	z_log_file=${arcdbg_dir}${fursan_log}.gz
	
	if [[ -f $n_log_file && -s $n_log_file ]];then
		mapfile -t unique_lines < <(grep 'Failed sending miles for Membership Number' $n_log_file | awk '{print $NF}' | tr -d '[]' | sort -u)

		mapfile -t request_bodies < <(cat $n_log_file | awk -v membership_numbers="$(printf "%s|" "${unique_lines[@]}" | sed 's/|$//')" '
		  BEGIN {
			split(membership_numbers, numbers, "|")
			for (i in numbers) {
			  membership_numbers_array[numbers[i]]
			}
		  }
		  /Calling service/ {
			membership_number = ""
			for (number in membership_numbers_array) {
			  if ($0 ~ number) {
				membership_number = number
				found = 1
				break
			  }
			}
		  }
		  found && /Request body/ {
			request_body = substr($0, index($0, "Request body :"))
			print request_body " Membership_ID=" membership_number
			found = 0
		  }
		')

		for body in "${request_bodies[@]}"; do
		  echo "$body" >> $EOD_MON_FILE
		done
	fi

	if [[ -f $z_log_file && -s $z_log_file ]];then
		mapfile -t unique_lines < <(zgrep 'Failed sending miles for Membership Number' $z_log_file | awk '{print $NF}' | tr -d '[]' | sort -u)

		mapfile -t request_bodies < <(zcat $z_log_file | awk -v membership_numbers="$(printf "%s|" "${unique_lines[@]}" | sed 's/|$//')" '
		  BEGIN {
			split(membership_numbers, numbers, "|")
			for (i in numbers) {
			  membership_numbers_array[numbers[i]]
			}
		  }
		  /Calling service/ {
			membership_number = ""
			for (number in membership_numbers_array) {
			  if ($0 ~ number) {
				membership_number = number
				found = 1
				break
			  }
			}
		  }
		  found && /Request body/ {
			request_body = substr($0, index($0, "Request body :"))
			print request_body " Membership_ID=" membership_number
			found = 0
		  }
		')

		for body in "${request_bodies[@]}"; do
		  echo "$body" >> $EOD_MON_FILE
		done
	fi

	echo "fursan_failure}" >>$EOD_MON_FILE
}

function execute_end_of_cycle
{
  date_str=$(date "+%Y%m28")
  logInfo "#### $ctx_sys_date - $date_str KSA-05, GBP-25 statement Corporate end of the month####"
  {
    printf "############################# KSA-05, GBP-25 statement Corporate end of the month ############################# \n"
    printf "END_OF_CYCLE_STARTED \n"
  } >> "$EOD_MON_FILE"

  if (( is_stmt_enabled == 1 )); then
    case "$ctx_sys_date" in
      "$(date "+%Y%m06")")
        logInfo "generate SAR statement"
        gen_SAR_stmt
        ;;
      "$(date "+%Y%m26")")
        logInfo "generate GBP statement"
        gen_GBP_stmt
        ;;
      *)
        if [[ "${ctx_sys_date:6:2}" == "01" ]]; then
          logInfo "eoc:ANB completed generating statement $last_day_of_month"
          gen_corp_stmt
        fi
        ;;
    esac
  else
    logInfo "statement generation disabled"
  fi
  logInfo "execute_end_of_cycle finished"
}

function gen_GBP_stmt
{
	logInfo "eoc:ANB completed generating statement"
	stmt_gen_file=/ctxdata/anb/stmt/$eoc_GBP_stmt_date/M_GBP_`date "+25%m"`
	cp $batchconfig_file $batchconfig_file".bak"
	sed -i 's/#genstmt.currency.default=826/genstmt.currency.default=826/g' $batchconfig_file
	cd $stmt_java_process_dir
	./start -a=genstmt -p -d=$eoc_GBP_stmt_date -i=ANB -c -f
	logInfo "Copying $stmt_gen_file to $split_merge_dir "
	cp $stmt_gen_file $split_merge_dir
	sed -i 's/genstmt.currency.default=826/#genstmt.currency.default=826/g' $batchconfig_file
}

function gen_SAR_stmt
{
	stmt_gen_file=/ctxdata/anb/stmt/$eoc_SAR_stmt_date/M_REGULAR_`date "+05%m"`
	cd $stmt_java_process_dir
	./start -a=genstmt -p -d=$eoc_SAR_stmt_date -i=ANB -c -f
	logInfo "Copying $stmt_gen_file to $split_merge_dir "
	cp $stmt_gen_file $split_merge_dir
	cd $split_merge_dir
	ATSEUP_STMT_FILE=$(ls -1 PRD.DU621A.ATSEUP.ANB258*)
	new_stmt_file_name=$(ls -1 M_REGULAR_`date "+05%m"`)
	mv $new_stmt_file_name $ATSEUP_STMT_FILE
	CONNECTION_STR=$CDFDI_SFTP_USER@$CDFDI_SFTP_SERVER
	
	sftp $CONNECTION_STR <<STATVIEW
cd /ctx-i/out/
pwd
put -r $ATSEUP_STMT_FILE
bye
STATVIEW

	#check and transfer the touch file
	ck_file_transfer

}

function ck_file_transfer
{
	pending_files_trans=0
	echo "check all edw fils transferred"
	for dfile in "${EDW_DAILY_FILES[@]}"
	do
		destdirfile=$edw_ctxi_out_dir$dfile$edw_file_yesterday_date
		echo "ls $edw_ctxi_out_dir$dfile$edw_file_yesterday_date* /dev/null" | sftp -b - $CDFDI_SFTP_USER@$CDFDI_SFTP_SERVER
		if [ $? -ne 0 ];   then
			destdirfile=$edw_ctxi_out_dir$dfile$edw_file_current_date
			echo "ls $edw_ctxi_out_dir$dfile$edw_file_current_date* /dev/null" | sftp -b - $CDFDI_SFTP_USER@$CDFDI_SFTP_SERVER
			if [ $? -ne 0 ];   then
				pending_files_trans=$(( pending_files_trans + 1 ))
			fi
		fi
	done
	
	if [[ $pending_files_trans -eq 0 ]]
	then
		touch $STATUS_FILE
		sftp $CONNECTION_STR <<STATVIEW
		cd /ctx-i/out/
		pwd
		put -r $STATUS_FILE
		bye
STATVIEW
	fi
}

function gen_corp_stmt
{
	stmt_gen_file=/ctxdata/anb/stmt/$eoc_CORP_stmt_date/M_REGULAR_${pre_ctx_sys_dt_mon}
	cd $stmt_java_process_dir
	./start -a=genstmt -p -d=$eoc_CORP_stmt_date -i=ANB -c -f
	logInfo "Copying $stmt_gen_file to $split_merge_dir "
	cp $stmt_gen_file $split_merge_dir
}

function log_file_archived
{
	#check the log file archived
	a_log_name=$1
	a_EOD_MON_FILE=$2
	a_log_process=$3
	a_current_process_dtl=$4
	ar_log_name=$arcdbg_dir$(echo $a_current_process_dtl | awk -F'-' '{print $1}')".gz"
	
	if [[ $(grep -ic "$check_arcdbg_proc" $a_EOD_MON_FILE) -gt 0 && -n $ar_log_name && -f $ar_log_name ]];then
		echo "$ar_log_name"
	elif [[ -f $a_log_name && -s $a_log_name && -f $a_EOD_MON_FILE &&  -s $a_EOD_MON_FILE ]] \
		|| [[ $(stat -c "%W" $a_EOD_MON_FILE) -lt $(stat -c "%W" $a_log_name) ]]
	then
		if [[ -n $ar_log_name && -f $ar_log_name ]]
		then
			echo "$ar_log_name"
		fi
	fi
	#check if the embossing file process finished then consider to read arcdbg as well
	#but file will not be there until the archival process executed
}

function add_remarks_texts
{
	RE_START_LINE=$1;RE_END_LINE=$2;RE_LOG_FILE=$3;RE_zip_log=$4;RE_COMMENTS=$5;RE_log_process=$6
	total_time_consumed="";total_no_records="";total_failed_records="";total_success_records=""
	TIME_CONSUME_PATTERN="Time consumed \[\d+ Hour\(s\) \d+ Minute\(s\) \d+ Second\(s\)"
	#handled the zip file 
	if [[ $RE_zip_log = ".gz" ]]
	then
		mapfile -t matches_tot_no_rec < <(gunzip -c "$RE_LOG_FILE" | sed -n "${RE_START_LINE},${RE_END_LINE}p" | grep -A 5 "Time consumed" | awk '/Total/ {print substr($0, index($0, "Total"))}' | sed 's/[^0-9]//g')
		total_no_records=$(printf "%s\n" "${matches_tot_no_rec[@]}" | awk '{sum+=$1} END {print sum}')
		mapfile -t matches_tot_fail_are < <(gunzip -c "$RE_LOG_FILE" | sed -n "${RE_START_LINE},${RE_END_LINE}p" | grep -A 5 "Time consumed" | awk '/Failed/ {print substr($0, index($0, "Failed"))}' | sed 's/[^0-9]//g')
		total_failed_records=$(printf "%s\n" "${matches_tot_fail_are[@]}" | awk '{sum+=$1} END {print sum}')
		mapfile -t matches_tot_succ_are < <(gunzip -c "$RE_LOG_FILE" | sed -n "${RE_START_LINE},${RE_END_LINE}p" | grep -A 5 "Time consumed" | awk '/Success/ {print substr($0, index($0, "Success"))}' | sed 's/[^0-9]//g')
		total_success_records=$(printf "%s\n" "${matches_tot_succ_are[@]}" | awk '{sum+=$1} END {print sum}')
		
	else 
		mapfile -t matches_tot_no_rec < <(sed -n "${RE_START_LINE},${RE_END_LINE}p" "$RE_LOG_FILE" | grep -A 5 "Time consumed" | awk '/Total/ {print substr($0, index($0, "Total"))}' | sed 's/[^0-9]//g')
		total_no_records=$(printf "%s\n" "${matches_tot_no_rec[@]}" | awk '{sum+=$1} END {print sum}')
		mapfile -t matches_tot_fail_are < <(sed -n "${RE_START_LINE},${RE_END_LINE}p" "$RE_LOG_FILE" | grep -A 5 "Time consumed" | awk '/Failed/ {print substr($0, index($0, "Failed"))}' | sed 's/[^0-9]//g')
		total_failed_records=$(printf "%s\n" "${matches_tot_fail_are[@]}" | awk '{sum+=$1} END {print sum}')
		mapfile -t matches_tot_succ_are < <(sed -n "${RE_START_LINE},${RE_END_LINE}p" "$RE_LOG_FILE" | grep -A 5 "Time consumed" | awk '/Success/ {print substr($0, index($0, "Success"))}' | sed 's/[^0-9]//g')
		total_success_records=$(printf "%s\n" "${matches_tot_succ_are[@]}" | awk '{sum+=$1} END {print sum}')
	fi
	remarks_value="${RE_log_process}${label_REMARKS}${PIPE_delimiter}${RE_COMMENTS}${PIPE_delimiter}${total_no_records}${PIPE_delimiter}${total_failed_records}${PIPE_delimiter}${total_success_records}"
	logInfo "remarks_value -->" $remarks_value
	printf "%-10s" " " >> $EOD_MON_FILE
	printf "%-10s\n" "$remarks_value" >> $EOD_MON_FILE
}

#Loading the eod processes
for script_name in "${eod_scripts_array[@]}"; do
	script_name=$script_dir$script_name
	log_file=$(grep -m 1 "logfile" $script_name | grep -oP '(?<=")[^"]*(?=")' | sed 's/\///g')
	#echo $script_name
	while read -r line; do
		fun_name="$(echo "${line}" | grep -oP '(?<=")[^"]*(?=")')"
		
		###If the subfunction is having another pl script then get the sub process as qwell 
		var_fun_without_inst=$(echo $fun_name | awk -F: '{print $1}')
		sub_fun_start_pattern="sub $var_fun_without_inst"
		if sed -n "/$sub_fun_start_pattern/,/$sub_end_return_pattern/p" $script_name | grep -q "\.pl"
		then
			extarct_script_name=$(echo $(sed -n "/$sub_fun_start_pattern/,/$sub_end_return_pattern/{/\.pl/{p;q}}" $script_name) | grep -o '[a-zA-Z0-9_]*\.pl')
			script_name_sub=$script_dir$extarct_script_name
			sub_log_file=$(grep -m 1 "logfile" $script_name_sub | grep -oP '(?<=")[^"]*(?=")' | sed 's/\///g')
			while read -r line; do
				sub_fun_name="$(echo "${line}" | grep -oP '(?<=")[^"]*(?=")')"
				eod_process_array+=("$sub_log_file-${sub_fun_name}-$ALERT_CRITICAL")
			done < <(sed -n "$(grep -n -m1  "$sub_start_pattern" "$script_name_sub" | cut -d: -f1),\
			$(grep -n -m1 $sub_end_pattern $script_name_sub | cut -d: -f1)p" ${script_name_sub} \
			| sed '/^[[:space:]]*#/d' | sed -n '/"/p' )
			continue
		fi
		###If the subfunction is having another pl script then get the sub process as qwell 
		
		eod_process_array+=("$log_file-${fun_name}-$ALERT_CRITICAL")
	done < <(sed -n "$(grep -n -m1  "$start_pattern" "$script_name" | cut -d: -f1),\
	$(grep -n -m1 $end_pattern $script_name | cut -d: -f1)p" ${script_name} \
	| sed '/^[[:space:]]*#/d' | sed -n '/"/p' )

done

#check if EOD already completed
if ls $spool_dir$finished_file_pattern > /dev/null 2>&1
then
	logInfo "EOD already completed exiting"
	exit;
fi

#Start the monitoring
while [ $i -lt ${#eod_process_array[@]} ]; do
	next_index=$((i + 1))
	current_process_dtl=${eod_process_array[$i]}
	next_process_dtl=${eod_process_array[$next_index]}
	
	declare -a log_array_detail=("${eod_process_array[$i]}")
	log_process="${log_array_detail[0]}"

	log_name="";process_name="";process_name="";priority="";next_process_name="";start_process="";end_process="";log_process="";process_check_pattern="";zip_log="";next_log_name=""
	log_name=$ctx_tmp_dir$(echo $current_process_dtl | awk -F'-' '{print $1}')
	next_log_name=$ctx_tmp_dir$(echo $next_process_dtl | awk -F'-' '{print $1}')
	process_name=$(echo "$current_process_dtl" | awk -F'-' '{print $2}')
	process_name_ns=$(echo "$process_name" | awk -F: '{print $1}')
	next_process_name=$(echo "$next_process_dtl" | awk -F'-' '{print $2}')
	priority=$(echo "$current_process_dtl" | awk -F'-' '{print $3}')
	start_process="Executing Action Number .* \[$process_name\]"
	end_process="Executing Action Number .* \[$next_process_name\]"
	log_process=$(echo $current_process_dtl | awk -F- '{print $1"-"$2}')
	process_check_pattern="$executing_action .* \[$process_name\]"
	
	eod_status_file=$(find "$spool_dir" -type f -name "$EOD_STATUS_TMP_FILE" -printf '%T@ %p\n' | sort -n | tail -1 | cut -d ' ' -f2-)
	logInfo $eod_status_file
	if [[ ! -z $eod_status_file ]]
	then
		EOD_MON_FILE=$eod_status_file
	fi
	
	#some of the process success/failure not properly handled
	if [[ ${excl_process_array[@]} =~ $process_name ]];then ((i++)); continue; fi

	eod_mon_file_created=$(stat -c "%W" "$EOD_MON_FILE")
	log_file_modified=$(stat -c "%Y" "$log_name")

	if [[ -f $EOD_MON_FILE &&  -s $EOD_MON_FILE && \
		-n $(grep -m1  $log_process$label_END $EOD_MON_FILE | head -1) ]]
	then
		((i++))
		logInfo "$log_process already completed continue the next process"
		continue
	elif [[ -f $log_name && ! -s $log_name ]] 
	then
		new_arch_log_file=$(log_file_archived "$log_name" "$EOD_MON_FILE" "$log_process" "$current_process_dtl")
		logInfo "new_arch_log_file-->" $new_arch_log_file
		if [[ -f $new_arch_log_file ]]
		then
			zip_log=".gz"
			log_name=$new_arch_log_file
		else 
			logInfo "$log_name is empty process not started existing $new_arch_log_file"
			write_to_report "$(get_current_datetime)" "$log_process" "$keyword_NOT_STARTED"
			mv_file_str=$spool_dir$(echo $EOD_MON_BASE_FILE"_"$process_name$ext_not_started | tr ':' '_')
			if [[ $mv_file_str != $EOD_MON_FILE ]]
			then
				move_eod_mon_file  $EOD_MON_FILE $mv_file_str
			fi
			exit;
		fi
	elif [[ -f $log_name &&  -s $log_name ]] \
		&& ! grep -q "$start_process" $log_name \
		&& [[ -z $(grep -m1  $log_process$label_START $EOD_MON_FILE | head -1) ]] #this check to make sure that process already started but log file archived
	then
		new_arch_log_file=$(log_file_archived "$log_name" "$EOD_MON_FILE" "$log_process" "$current_process_dtl")
		logInfo "new_arch_log_file_start_process-->"$new_arch_log_file
		echo "new_arch_log_file_start_process-->"$new_arch_log_file
		if [[ -f $new_arch_log_file ]]
		then
			zip_log=".gz"
			log_name=$new_arch_log_file
		else 
			echo "new_arch_log_file_start_process --> $new_arch_log_file"
			#write_to_report "$(get_current_datetime)" "$log_process" "$keyword_NOT_STARTED"
			mv_file_str=$spool_dir$(echo $EOD_MON_BASE_FILE"_"$process_name$ext_not_started | tr ':' '_')
			if [[ $mv_file_str != $EOD_MON_FILE ]]
			then
				#mv $EOD_MON_FILE $mv_file_str
				move_eod_mon_file  $EOD_MON_FILE $mv_file_str
			fi
			#raise alert since the process seems not started
			log_alert "$log_name" "$log_process" "$keyword_NOT_STARTED" "" "$ALERT_WARNING"
			exit;
		fi
	fi
	
	logInfo ">>> $log_process $log_name"
	#derive the EOD status file
	declare -A report_detail_array;index=0;start_time="";check_log="";process_status="";eod_log_start_date="";eod_log_end_date=""
	if [[ -f $log_name ]]
	then
		declare -a log_array_detail=("$label_time" "$label_success" "$label_fatal")
		while [[ $index -lt ${#log_array_detail[@]} ]]
		do
			start_time=""; check_log="";process_status="";start_process_line="";next_process_line=""
			eod_log_start_date="";eod_log_end_date="";tmp_start_date="";tmp_end_date=""
			token_type="${log_array_detail[$index]}"
			logInfo "token_type -->$token_type"
			if [[ $token_type == $label_fatal || $token_type == $label_success || $token_type == $label_time ]]
			then
				#Sometimed we may not be able to find the start line if the file archived after 12, so start from the begining of the file.
				if [[ $zip_log = ".gz" ]]
				then
					log_name=$new_arch_log_file
					start_process_line=$( [[ -z "$(zgrep "$start_process" $log_name)" && ! -z $(zgrep -m1  $log_process$label_START $EOD_MON_FILE | head -1) ]] && echo "1" || echo "$(zgrep -n "$start_process" "$log_name" | tail -1 | cut -d: -f1)" )
					next_process_line=$( [ -z "$(zgrep "$end_process" $log_name)" ] && echo "$(zcat  $log_name | wc -l)" || echo "$(zgrep -n "$end_process" "$log_name" | tail -1 | cut -d: -f1)" )
					grep_line_text=$(gunzip -c "$log_name" | sed -n "${start_process_line},$((next_process_line + 2))p")
					tmp_start_date=$(echo "$grep_line_text" | head -3 | tail -1 | awk -F'[][]' '{print $2}')
					tmp_end_date=$(echo "$grep_line_text" | tail -1 | tail -1 | awk -F'[][]' '{print $2}')
				else
					start_process_line=$( [[ -z "$(grep "$start_process" $log_name)" && ! -z $(grep -m1  $log_process$label_START $EOD_MON_FILE | head -1) ]] && echo "1" || echo "$(grep -n "$start_process" "$log_name" | tail -1 | cut -d: -f1)" )
					next_process_line=$( [ -z "$(grep "$end_process" $log_name)" ] && echo "$(wc -l < $log_name)" || echo "$(grep -n "$end_process" "$log_name" | tail -1 | cut -d: -f1)" )
					grep_line_text=$(sed -n "${start_process_line},$((next_process_line + 2))p" "$log_name")
					
					tmp_start_date=$(echo "$grep_line_text" | head -3 | tail -1 | awk -F'[][]' '{print $2}')
					tmp_end_date=$(echo "$grep_line_text" | tail -1 | tail -1 | awk -F'[][]' '{print $2}')
				fi
				
				eod_log_start_date=$([ "$(convert_log_datetime $tmp_start_date)" = "0" ] && get_current_datetime || convert_log_datetime $tmp_start_date "000")
				eod_log_end_date=$([ "$(convert_log_datetime $tmp_end_date)" = "0" ] && get_current_datetime || convert_log_datetime $tmp_end_date "$(date +%3N)")
				if [[ $token_type == $label_fatal ]]
				then
					line_number=$(grep -niE -m 1  "$keyword_FATAL|$process_name_ns.*$keyword_FATAL|$keyword_FATAL.*$process_name_ns|$keyword_FAILED.*$process_name_ns|$process_name_ns.*$keyword_FAILED" <<< "$grep_line_text" | cut -d: -f1)
					check_log=$( [ -n "$line_number" ] && echo $(echo "$grep_line_text" | sed "${line_number}q;d") ||  echo "" )
				elif [[ $token_type == $label_success ]]
				then
					line_number=$(grep -niE -m 1  "$process_name_ns.*$keyword_SUCCESSFUL|$keyword_SUCCESSFUL.*$process_name_ns|$keyword_SUCCESSFUL" <<< "$grep_line_text" | cut -d: -f1)
					check_log=$( [ -n "$line_number" ] && echo $(echo "$grep_line_text" | sed "${line_number}q;d") ||  echo "" )
				fi
			fi
			
			logInfo "$log_process - $log_name <<->> $process_name $process_name_ns <<->> $start_process <<->> $end_process  <-- $start_process_line - $next_process_line --> $token_type -->$check_log"
			
			if [[ $token_type == $label_time ]] && \
				[[ ! -f $EOD_MON_FILE || \
				-z $(grep -m1  $process_name$label_START $EOD_MON_FILE | head -1) ]]
			then
				write_to_report "$log_process" "[$eod_log_start_date]" 
			elif [[ -n $check_log && $token_type == $label_fatal && -z $(grep -m1  $log_process$label_END $EOD_MON_FILE | head -1) ]]
			then
				#check the fatal error can be ignored
				logInfo "check the fatal error can be ignored"
				if [[ ${excl_failed_process_array[@]} =~ $process_name ]]
				then
					write_to_report "$log_process$label_SUCCESS_FAIL_ENTRY$check_log :: $keyword_failed_ignored "
					add_remarks_texts "$start_process_line" "$next_process_line" "$log_name" "$zip_log" "$keyword_success_with_errors" "$log_process"
					write_to_report "$log_process$label_END" "$label_success [$eod_log_end_date]"
				else 
					#write_to_report "$check_log"
					write_to_report "$log_process$label_SUCCESS_FAIL_ENTRY$check_log"
					
					#if the threshold is met check for the success
					#Sometmes process failed but ignored in the failure and to proceed the EOD
					logInfo "Sometmes process failed but ignored in the failure and to proceed the EOD"
					
					fail_threshold=$(ck_critical_threshold "$log_process")
					logInfo "fail_threshold --> $fail_threshold "
					#rename the file with the current process if alert type mentioned in the log
					if [[ $priority == $ALERT_CRITICAL && $fail_threshold != "1" ]];then
						#marking the keyword as failed to pick the process next time util it get SUCCESS
						process_status="FAILED"
						failed_process_rep_str=${log_process/-/-failed-}
						log_alert "$log_name" "$log_process$" "$keyword_FAILED" "$failed_process_rep_str" "$priority"
						failed_mv_file_str=$spool_dir$(echo $EOD_MON_BASE_FILE"_"$process_name$ext_failed | tr ':' '_')
						if [[ $failed_mv_file_str != $EOD_MON_FILE ]]
						then
							#mv $EOD_MON_FILE $failed_mv_file_str
							move_eod_mon_file  $EOD_MON_FILE $failed_mv_file_str
						fi
						#exit if the EOD failed/fatal
						exit;
					fi
				fi
			elif [[ -n $check_log && $token_type == $label_success && -z $(grep -m1  $log_process$label_END $EOD_MON_FILE | head -1) ]]
			then
				write_to_report "$log_process$label_SUCCESS_FAIL_ENTRY$check_log"
				process_status="SUCCESS" 
				add_remarks_texts "$start_process_line" "$next_process_line" "$log_name" "$zip_log" "$keyword_success_without_errors" "$log_process"
				break
			fi
			
			((index++))
		done
		
		if [ ! -z $process_status ]
		then
			write_to_report "$log_process$label_END" "$process_status [$eod_log_end_date]"
			
			#check the end of cycle
			if [[ $process_name == $eoc_process_name \
				&& -n $(grep -m1  $log_process$label_END $EOD_MON_FILE | head -1) \
				&& -z $(grep -m1  $EOD_START_LABEL $EOD_MON_FILE | head -1)	]]
			then
				execute_end_of_cycle &
			fi
			
			#Check embossing files generated then get the embossing file history and 
			#No of base2/IPM records loaded
			if [[ $process_name == $emboss_close_batch_pname \
				&& -n $(grep -m1  $log_process$label_END $EOD_MON_FILE | head -1) \
				&& -z $(grep -m1  $EOD_START_LABEL $EOD_MON_FILE | head -1)	]]
			then
				logInfo " <<->> embossing_settlemet_status <<->> "
				embossing_settlemet_status
			fi
			
		elif [[ -z $(grep -m1  $log_process$label_END $EOD_MON_FILE | head -1) ]]
		then
			mv_file_str=$spool_dir$(echo $EOD_MON_BASE_FILE"_"$process_name$ext_runnning | tr ':' '_')
			if [[ $mv_file_str != $EOD_MON_FILE ]]
			then
				#mv $EOD_MON_FILE $mv_file_str
				move_eod_mon_file  $EOD_MON_FILE $mv_file_str
			fi
			exit;
		fi
	fi
	
	((i++))
	
	#Check all process completed
	if [ ${#eod_process_array[@]} == $i ]
	then
		#log the fursan failure, for the notifiation
		populate_fursan_failed
		
		fin_mv_file_str=$spool_dir$EOD_MON_BASE_FILE"_"$current_date$ext_finished
		#mv $EOD_MON_FILE $fin_mv_file_str
		move_eod_mon_file $EOD_MON_FILE $fin_mv_file_str
	fi
done