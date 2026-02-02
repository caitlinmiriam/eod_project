#!/bin/bash
#title          : dashboard_eod.sh
#description    : Script to prepare the EOD dashboard
#author		 	: Nizil
#version        : 0.1    
#usage		 	: bash dashboard_eod.sh
#notes          : Install Vim or putty to use this script.
#bash_version   : 4.4.20(1)-release/${BASH_V

. /cortex/anb/scripts/monitoring_scripts/setdb_env.sh
. /cortex/anb/scripts/sftp_scripts/load_sftp_setup.sh

completed_process_array=()
declare -A process_key_array
ctx_sys_date=$(sysdate)
ctx_bus_date=$(date -d "$ctx_sys_date" +"%B %d, %Y")
emb_ctx_sys_date=$(date -d "${ctx_sys_date:0:4}-${date_str:4:2}-${date_str:6:2} -1 days" +"%d-%b-%y")
sftp_app_support_dir="/cortexfiles/app_support"
current_date="$(date +"%Y%m%d")"
#Loading the eod processes
declare -a eod_scripts_array=("authload.pl" "embossandfee.pl" "autheod.pl" "ccs_eod.pl" "reports_eod.pl" "vcfeod.pl")
eod_process_array=()
m_time_process_array=()
					
script_dir="/cortex/anb/scripts/"
ctx_tmp_dir="/cortex/anb/tmp/"
start_pattern="actions = "
end_pattern=");"
eoc_process_name="eoc:ANB"
eod_spool_dir=/ctxdata/anb/app_monitoring/spool

sub_start_pattern="actions = "
sub_end_pattern=");"
sub_end_return_pattern="return"

excl_process_array=("prepare_FDI_last_files" "prepare_FDI_empty_files" "fursanmilesnotif:ANB" "templimitexpnotif:ANB")
excl_failed_process_array=("VCFEOD-expvcf:ANB")
fatal_alert="FATAL"

#HTML file labels and values
eod_graph_title="EOD Graph.."
out_settle_file_l="BASE2/IPM"
out_settle_visa_l="VISA"
out_settle_master_l="Master"
out_next_process_l="Next Process"
out_ourrent_process_l="Current Process"
out_eod_log_l="EODLOG"
out_ccseod_log_l="CCSEOD"
tot_set_file="No. Files"
tot_visa_set="Total Visa:"
tot_master_set="Total Master:"
eod_title="END OF DAY"
proc_edw_hr_lbl="EDW"
proc_gw_hr_lbl="GATEWAY"
proc_vcf_hr_lbl="VCF"
proc_alerts_hr_lbl="ALERTS"
#

eod_mon_stat_file="CTX.EOD.STAT"
calculate_time_difference_dboard() {
  local date1="$1"
  local date2="$2"

  # Convert dates to seconds with milliseconds
  local seconds1=$(date -d "${date1:6:4}-${date1:3:2}-${date1:0:2} ${date1:11:8}.${date1:20:3}" +%s.%3N)
  local seconds2=$(date -d "${date2:6:4}-${date2:3:2}-${date2:0:2} ${date2:11:8}.${date2:20:3}" +%s.%3N)

  # Calculate time difference in milliseconds
  local time_diff_ms=$(bc <<< "scale=0; ($seconds2 - $seconds1) * 1000")

  # Calculate hours, minutes, seconds, and milliseconds
  local hours=$(bc <<< "scale=0; $time_diff_ms / (1000 * 3600)")
  local minutes=$(bc <<< "scale=0; ($time_diff_ms % (1000 * 3600)) / (1000 * 60)")
  local seconds=$(bc <<< "scale=0; ($time_diff_ms % (1000 * 60)) / 1000")
  local milliseconds=$(bc <<< "scale=0; $time_diff_ms % 1000")

  # Assign result to variable
  local result=$(printf "%dh:%02dm:%02ds:%03.0fms" $hours $minutes $seconds $milliseconds)
  echo "$result"
}

function get_in_milliseconds {
  local date1="$1"
  local date2="$2"

  # Convert dates to seconds with milliseconds
  local seconds1=$(date -d "${date1:6:4}-${date1:3:2}-${date1:0:2} ${date1:11:8}.${date1:20:3}" +%s%N)
  local seconds2=$(date -d "${date2:6:4}-${date2:3:2}-${date2:0:2} ${date2:11:8}.${date2:20:3}" +%s%N)

  # Calculate time difference in milliseconds
  local time_diff_ms=$((($seconds2 - $seconds1) / 100000))

  echo "${time_diff_ms%.*}" 
}

function calculate_minutes
{
  local date1=$1
  local date2=$2

  # Remove milliseconds
  date1=${date1%.*}
  date2=${date2%.*}

  # Convert dates to seconds since epoch
  local seconds1=$(date -d "${date1:6:4}-${date1:3:2}-${date1:0:2} ${date1:11:8}" +%s)
  local seconds2=$(date -d "${date2:6:4}-${date2:3:2}-${date2:0:2} ${date2:11:8}" +%s)

  # Calculate the difference in seconds
  local diff_seconds=$((seconds2 - seconds1))

  # Calculate the difference in minutes
  local diff_minutes=$((diff_seconds / 60))

  if [ $diff_minutes -gt 60 ]; then
    hours=$((diff_minutes / 60))
    minutes=$((diff_minutes % 60))
    echo "${hours} hrs ${minutes} min"
  else
    echo "${diff_minutes} min"
  fi

}

function calc_min {
  local date1=$1
  local date2=$2

  # Remove milliseconds
  date1=${date1%.*}
  date2=${date2%.*}

  # Convert dates to seconds since epoch
  local seconds1=$(date -d "${date1:6:4}-${date1:3:2}-${date1:0:2} ${date1:11:8}" +%s)
  local seconds2=$(date -d "${date2:6:4}-${date2:3:2}-${date2:0:2} ${date2:11:8}" +%s)

  # Calculate the difference in seconds
  local diff_seconds=$((seconds2 - seconds1))

  # Calculate the difference in minutes
  local diff_minutes=$((diff_seconds / 60))

   echo "$diff_minutes"
}

calculate_percentage() {
  local part=$1
  local total=$2
  local percentage=$(( (part * 100) / total))
  echo "$percentage"
}

calculate_process_percentage() {
	local start_datetime=$1
	local end_datetime=$2
	local process_start=$3
	local process_end=$4

	local start_epoch=$(date -d "${start_datetime:6:4}-${start_datetime:3:2}-${start_datetime:0:2} ${start_datetime:11:8}" +%s)
	start_epoch=$((start_epoch * 1000 + 10#${start_datetime##*.}))

	local end_epoch=$(date -d "${end_datetime:6:4}-${end_datetime:3:2}-${end_datetime:0:2} ${end_datetime:11:8}" +%s)
	end_epoch=$((end_epoch * 1000 + 10#${end_datetime##*.}))

	local process_start_epoch=$(date -d "${process_start:6:4}-${process_start:3:2}-${process_start:0:2} ${process_start:11:8}" +%s)
	process_start_epoch=$((process_start_epoch * 1000 + 10#${process_start##*.}))

	local process_end_epoch=$(date -d "${process_end:6:4}-${process_end:3:2}-${process_end:0:2} ${process_end:11:8}" +%s)
	process_end_epoch=$((process_end_epoch * 1000 + 10#${process_end##*.}))

	local total_duration=$((end_epoch - start_epoch))
	local process_duration=$((process_end_epoch - process_start_epoch))

	local percentage=$(bc -l <<< "scale=2; ($process_duration * 100) / $total_duration")

	if (( $(bc -l <<< "$percentage <= 0") )); then
		echo 1
	else
		printf "%.0f\n" "$percentage"
	fi
}

time_to_hours_minutes() {
	local time_string=$1
	local hours=$(echo "$time_string" | sed 's/h.*//')
	local minutes=$(echo "$time_string" | sed 's/.*h://; s/m.*//')
	local seconds=$(echo "$time_string" | sed 's/.*m://; s/s.*//')
	local milliseconds=$(echo "$time_string" | sed 's/.*s://; s/ms//')
	local total_minutes=$(bc -l <<< "scale=0; $hours * 60 + $minutes + $seconds / 60 + $milliseconds / 60000")
	local hours_result=$(( total_minutes / 60 ))
	local minutes_result=$(( total_minutes % 60 ))
	echo "${hours_result} hours ${minutes_result} minutes"
}

 tot_minutes() {
  date1=$1
  date2=$2

  seconds1=$(date -d "${date1:6:4}-${date1:3:2}-${date1:0:2} ${date1:11:8}" +%s)
  milliseconds1=${date1:20:3}
  seconds2=$(date -d "${date2:6:4}-${date2:3:2}-${date2:0:2} ${date2:11:8}" +%s)
  milliseconds2=${date2:20:3}

  total_milliseconds1=$((seconds1 * 1000 + milliseconds1))
  total_milliseconds2=$((seconds2 * 1000 + milliseconds2))

  diff_milliseconds=$((total_milliseconds2 - total_milliseconds1))
  diff_minutes=$(bc -l <<< "scale=2; $diff_milliseconds / 60000")

  echo "$diff_minutes"
}

d_format_time() {
  input_string="$1"
  if [[ $input_string =~ ^0h:0m:0s:(.*) ]]; then
    echo "${BASH_REMATCH[1]}"
  elif [[ $input_string =~ ^0h:0m:(.*) ]]; then
    echo "${BASH_REMATCH[1]//:/ }"
  elif [[ $input_string =~ ^0h:(.*) ]]; then
    echo "${BASH_REMATCH[1]//:/ }"
  else
    echo "${input_string//:/ }"
  fi

}

process_detail_html_str=""
function add_process_details_row
{
	local group=("$@")
	process_detail_html_str+="<div class='process-container'>"
	for proc_detail_var in "${group[@]}"; do
		total_completed_process=$(( total_completed_process + 1))
		#echo "proc_detail_var --> $proc_detail_var"
		IFS='|' read -ra process_detail_array <<< "$proc_detail_var"
		d_process_name="${process_detail_array[0]}"
		d_start_time=$(echo "${process_detail_array[1]}" | cut -d' ' -f2)
		d_end_time=$(echo "${process_detail_array[2]}" | cut -d' ' -f2)
		d_time_percent="${process_detail_array[4]}"
		d_status="${process_detail_array[3]}"
		d_total_time=$(d_format_time "${process_detail_array[5]}")
		d_total_processed="${process_detail_array[6]}"
		d_total_failed="${process_detail_array[7]}"
		d_total_success="${process_detail_array[8]}"
		d_total_failed_percent=0
		d_total_success_percent=0
		if [[ $d_total_processed -ne 0 ]]
		then
			d_total_failed_percent=$(calculate_percentage $d_total_failed $d_total_processed)
			d_total_success_percent=$(calculate_percentage $d_total_success $d_total_processed)
			#to avoid dispaying red bar
			if [[ $d_total_failed_percent -eq 0 ]]
			then
				d_total_failed_percent=5
			fi
			
			if [[ $d_total_success_percent -eq 0 ]]
			then
				d_total_success_percent=5
			fi
		fi
		
		#Adding alerts
		if [[ $d_total_failed -gt 0 ]]
		then
			((total_alerts++))
			add_alerts "Process <font color='#05DF72'>$d_process_name </font> has (<font color='#F8FAFC'>$d_total_failed</font>) failure(s)"
		fi
		
		if [[ $tot_min -gt 20 ]]
		then
			((total_alerts++))
			add_alerts "Process <font color='#05DF72'>$d_process_name </font> took (<font color='#F8FAFC'>$tot_min min</font>) to complete"
		fi
		
		tot_min=$(calc_min "${process_detail_array[1]}" "${process_detail_array[2]}" )
		if [[ $tot_min -gt 20 || $d_total_failed -gt 0 ]]
		then
			process_detail_html_str+="<div class='process-box blink'>"
		else 
			process_detail_html_str+="<div class='process-box'>"
		fi
		
		process_detail_html_str+="<h2 style='text-align: center;'>${d_process_name}</h2>"
		process_detail_html_str+="<div class='process-details-container'>"
			process_detail_html_str+="<div class='process-details'>"
				process_detail_html_str+="<p><strong>Start Time:</strong> ${d_start_time}</p>"
				process_detail_html_str+="<p><strong>End Time:</strong> ${d_end_time}</p>"
				if [[ $d_total_processed -gt 0 ]];then
					process_detail_html_str+="<p><strong>Total Time:</strong> <span class='process-total-time'>${d_total_time}</span></p>"
				fi
				process_detail_html_str+="<p><strong>Status:</strong> ${d_status}</p>"
				
				if [[ $d_total_failed -gt 0 ]];then
					process_detail_html_str+="<p><strong>Remarks:</strong> <span class='process-total-time'>$d_total_failed Item{s) failed</span></p>"
				elif [[ $tot_min -gt 20 ]];then
					process_detail_html_str+="<p><strong>Remarks:</strong> <span class='process-total-time'>Took 20+ minutes</span></p>"
				elif [[ $d_total_processed -le 0 ]];then
					process_detail_html_str+="<p>&nbsp;</p>"
				fi
			process_detail_html_str+="</div>"
			if [[ $d_total_processed -gt 0 ]]
			then
				process_detail_html_str+="<div class='pro-stat-graph-container' style='position: relative; '>"
					process_detail_html_str+="<div class='pro-stat-bar-container'>"
						process_detail_html_str+="<div class='pro-stat-bar' style='height: 100%;background-color: #3498db;'></div>"
						process_detail_html_str+="<div class='pro-stat-value'>${d_total_processed}</div>"
					process_detail_html_str+="</div>"
					process_detail_html_str+="<div class='pro-stat-bar-container'>"
						process_detail_html_str+="<div class='pro-stat-bar' style='height: ${d_total_success_percent}%;background-color: #2ecc71;'></div>"
						process_detail_html_str+="<div class='pro-stat-value'>${d_total_success}</div>"
					process_detail_html_str+="</div>"
					process_detail_html_str+="<div class='pro-stat-bar-container'>"
						process_detail_html_str+="<div class='pro-stat-bar' style='height: ${d_total_failed_percent}%;background-color: #e74c3c;'></div>"
						process_detail_html_str+="<div class='pro-stat-value'>${d_total_failed}</div>"
					process_detail_html_str+="</div>"
				process_detail_html_str+="</div>"
			else
				process_detail_html_str+="<div class='total-time-timer'>"
					process_detail_html_str+="<span class='total-time-timer-icon-red'>&#128340;</span>"
					process_detail_html_str+="<span class='total-time-timer-text'>${d_total_time}</span>"
				process_detail_html_str+="</div>"
			fi
			process_detail_html_str+="</div>"
			if [[ $tot_min -gt 20 || $d_total_failed -gt 0 ]];then
				process_detail_html_str+="<div class='graph'>"
					process_detail_html_str+="<div class='progress high-time' style='width: 100%;'></div>"
				process_detail_html_str+="</div>"
			else 
				process_detail_html_str+="<div class='graph'>"
					process_detail_html_str+="<div class='progress' style='width: 100%;'></div>"
				process_detail_html_str+="</div>"
			fi
		process_detail_html_str+="</div>"
	done
	process_detail_html_str+="</div>"
}	

last_process="";last_process_start_time="";last_process_end_time="";last_process_status="";
current_process="";current_process_start_time="";current_process_end_time="";current_process_log="";
current_process_status="";next_process="";next_process_start_time="";next_process_end_time="";
next_process_status="";total_time="";total_time_in_hhmm="";
eod_start_time="";eod_end_time="";eod_process_status="";current_process_dtl=""
function get_processes_details
{
	cd /ctxdata/anb/app_monitoring/spool
	i=0
	file_name=$(ls -1 CTX.EOD.STAT*)
	#echo $file_name
	PROCESS_LIST_HTML_BODY=""
	eod_start_time=$(grep -m 1 ":::>" $file_name | awk -F'[][]' '{print $2}')
	eod_end_time=$(grep "_END:::>" $file_name | tail -n 1 | awk -F'[][]' '{print $2}')
	no_of_process_completed=0
	tot_eod_ms=$(get_in_milliseconds "$eod_start_time" "$eod_end_time")
	while [ $i -lt ${#eod_process_array[@]} ]; do
		process_log=$(echo ${eod_process_array[$i]} | cut -d '-' -f 1-2)
		process_name=$(echo "$process_log" | cut -d '-' -f 2- | cut -d '.' -f 2)
		if grep -q "${process_log}:::>" $file_name && grep -q "${process_log}_END:::>" $file_name 
		then
			current_process_log=$(echo ${eod_process_array[$i]} | cut -d '-' -f 1)
			start_process=$(grep -m 1 "${process_log}:::>" $file_name)
			end_process=$(grep -m 1 "${process_log}_END:::>" $file_name)
			remark_process=$(grep -m 1 "${process_log}_REMARKS" $file_name)

			IFS='|' read -ra remark_arr  <<<  "$remark_process"
			#CCSEOD-backuptables_step3_REMARKS|Successfully completed||0|0|0
			total_no_records="${remark_arr[2]}"
			total_failed_records="${remark_arr[3]}"
			total_success_records="${remark_arr[4]}"
			
			start_process_time=$(echo $start_process | awk -F'[][]' '{print $2}')
			end_process_time=$(echo $end_process | awk -F'[][]' '{print $2}')
			process_status=$(echo $end_process | awk -F 'END:::>|\\[' '{print $2}' | xargs)
			
			#echo "process_name--> $start_process_time"
			if [[ ${excl_process_array[@]} =~ $process_name ]];
			then 
				((i++))
				continue
			fi
			time_diff=$(calculate_time_difference_dboard "$start_process_time" "$end_process_time")
			#percentage=$(calculate_process_percentage "$eod_start_time" "$eod_end_time" "$start_process_time" "$end_process_time")
			p_milliseconds=$(get_in_milliseconds "$start_process_time" "$end_process_time")
			
			percentage=$(calculate_percentage "$p_milliseconds" "$tot_eod_ms")
			#echo ".... $p_milliseconds .... $percentage"
			fin_array_val="${process_name}|${start_process_time}|${end_process_time}|${process_status}|${p_milliseconds}|${time_diff}|${total_no_records}|${total_failed_records}|${total_success_records}|${percentage}"
			
			#echo $fin_array_val
			((no_of_process_completed++))
			completed_process_array+=("$fin_array_val")
			process_key_array+=(["$process_name"]="$fin_array_val")
			
			last_process=$process_name
			last_start_process=$(grep -m 1 "${process_log}:::>" $file_name)
			last_process_start_time=$(echo $last_start_process | awk -F'[][]' '{print $2}' | cut -d' ' -f2)
			last_process_end_time=$(echo $end_process | awk -F'[][]' '{print $2}' | cut -d' ' -f2)
			last_process_status="Completed"
			current_process_dtl=$last_process_end_time
		elif grep -q "${process_log}:::>" $file_name 
		then
			current_process=$process_name
			current_start_process=$(grep -m 1 "${process_log}:::>" $file_name)
			current_process_start_time=$(echo $current_start_process | awk -F'[][]' '{print $2}' | cut -d' ' -f2)
			current_process_status="In-Progress"
			eod_process_status="Running"
			current_process_dtl=$current_process_start_time
		fi
		((i++))
	done
	
	next_process=$(echo "${eod_process_array[$no_of_process_completed]}" | awk -F'-' '{print $2}')
	excluded_pro_count=${#excl_process_array[@]}
	#echo $no_of_process_completed  $excluded_pro_count
	#no_of_process_completed=$(( no_of_process_completed + excluded_pro_count ))
	
	#echo ${#eod_process_array[@]} 
	#process started but not completed
	if [[ -z $current_process && $no_of_process_completed -ne ${#eod_process_array[@]} ]]
	then
		current_process="$next_process"
		current_process_start_time=""
		eod_process_status="Not started"
		next_process_start_time=""
		next_process_end_time=""
		next_process_status="Process not started"
		current_process_dtl=""
	elif [[ $no_of_process_completed -eq ${#eod_process_array[@]} ]]
	then
		next_process=$last_process
		current_process=$last_process
		current_process_start_time=$last_process_start_time
		current_process_end_time=$last_process_end_time
		current_process_status="EOD Completed"
		eod_process_status="EOD Completed"
		current_process=$eod_start_time
		current_process_dtl=$eod_end_time
	elif [[ -n $current_process && $(( no_of_process_completed + 1 )) -eq ${#eod_process_array[@]}  ]]
	then
		next_process="Not Available"
	fi
	total_eod_time=$(calculate_time_difference_dboard "$eod_start_time" "$eod_end_time")
}

emmboss_bar_html_str=""
color_code_arry=("#FFC0CB" "#FF1493" "#FF00FF" "#FFA500" "#FFFF00" "#BDB76B" "#ADFF2F" "#32CD32" "#9ACD32" "#DAA520" "#F5FFFA" "#FFE4E1" "#AFEEEE" "#DA70D6" )
red_color_code="#ff3333"
color_code_arr_len=${#color_code_arry[@]}
function build_emboss_bars
{
	if [ ${#print_card_summary[@]} -gt 0 ]; then
		for emb_logo in "${!print_card_summary[@]}"; do
			random_color_indx=$(( RANDOM % color_code_arr_len ))
			random_color=${color_code_arry[$random_color_indx]}
			no_of_cards=${print_card_summary[$emb_logo]}
			bar_height_percent=$(calculate_percentage $no_of_cards $all_card_count)
			#Add the below to make the graph more height
			bar_height_percent=$(( bar_height_percent + 30 ))
			logo_name_val="${card_logo_array[$emb_logo]}"
			emmboss_bar_html_str+="<div class='v-bar tooltip' title='${logo_name_val}' style='height: ${bar_height_percent}%; background-color: ${random_color};'>"
				emmboss_bar_html_str+="<span class='tooltiptext'>${logo_name_val}</span>"
				emmboss_bar_html_str+="<div class='v-bar-label-top'>${no_of_cards}</div>"
				emmboss_bar_html_str+="<div class='v-bar-label-bottom'>${emb_logo}</div>"
			emmboss_bar_html_str+="</div>"
			
		done
		
		if [[ $failed_card_count -gt 0 ]]
		then
			#Add the below to make the graph more height
			failed_percent=$(( failed_percent + 20 ))

			emmboss_bar_html_str+="<div class='v-bar blink-bar-animation' style='height: ${failed_percent}%; background-color: ${red_color_code};' onclick='openPopup()'>"
				emmboss_bar_html_str+="<div class='v-bar-label-top'>${failed_card_count}</div>"
				emmboss_bar_html_str+="<div class='v-bar-label-bottom'>Failed</div>"
			emmboss_bar_html_str+="</div>"
			
			emmboss_bar_html_str+="<div id='popup'>"
				emmboss_bar_html_str+="<div id='popup-header'>"
					emmboss_bar_html_str+="<h2>Failed Embossing files</h2>"
				emmboss_bar_html_str+="</div>"
				emmboss_bar_html_str+="<div id='popup-body'>"
				for failed_emb_name in "${failed_emboss_cards_array[@]}"; do
					IFS='|' read -ra emb_f_array <<< "$failed_emb_name"
					pan_val=${emb_f_array[1]}
					failed_reason_val=${emb_f_array[2]}
					if [[ -n $failed_reason_val ]];then
						#failed_reason_val="Reason not Available, check with App Support"
						emmboss_bar_html_str+="<p>$pan_val &nbsp;&nbsp;: <font color='red'>$failed_reason_val</font></p>"
					fi
					
				done
				emmboss_bar_html_str+="</div>"
				emmboss_bar_html_str+="<div id='popup-footer'>"
					emmboss_bar_html_str+="<button style='width: 100px; height: 30px;' onclick='closePopup()'>Cancel</button>"
				emmboss_bar_html_str+="</div>"
			emmboss_bar_html_str+="</div>"
		fi
	else
		emmboss_bar_html_str+="<div class='not-avail-icon-container' style='position: relative; left: -10px;'>"
		emmboss_bar_html_str+="<span>&#9888;</span>"
		emmboss_bar_html_str+="<br>Embossing Data Not Available </div>"
	fi
}


####Embossing files statistics
declare -A print_card_summary
declare -A settlement_summary
declare -A card_logo_array
failed_emboss_cards_array=()
emb_cur_date=`date -d "yesterday" "+%Y%m%d"`
all_card_count=0;failed_card_count=0;success_card_count=0;no_of_settlement_files=0
total_settlment_txns=0;visa_settlement_percent=0;master_settlement_percent=0
total_visa_base2_txns=0;total_master_ipm_txns=0
function emboss_settlement_details
{
pwd
if grep -q -e "embossing_file_auth_load{" -e  "embossing_file_auth_load}" $spool_file_name 
then
	start_line_no=$(grep -n "embossing_file_auth_load{" $spool_file_name | cut -d: -f1)
	end_line_no=$(grep -n "embossing_file_auth_load}" $spool_file_name | cut -d: -f1)
	while IFS= read -r line;do
		if  [[ $line =~ ^[0-9] ]];then
			IFS='|' read -ra emb_line_array <<< "$line"
			emb_card_count=${emb_line_array[0]}
			emb_card_logo=${emb_line_array[1]}
			emb_print_status=${emb_line_array[2]}
			logo_name=${emb_line_array[3]}
			all_card_count=$((all_card_count + emb_card_count))
			card_logo_array+=(["$emb_card_logo"]="$logo_name")
			
			if [[ -n "${print_card_summary["$emb_card_logo"]}" ]] 
			then
			  card_count="${print_card_summary[$emb_card_logo]}";
			  card_count=$(( card_count + emb_card_count ))
			  print_card_summary+=(["$emb_card_logo"]="$card_count")
			else
			  print_card_summary+=(["$emb_card_logo"]=$emb_card_count)
			fi
		elif [[ $line =~ ^/ ]];then
			((no_of_settlement_files=no_of_settlement_files+1))
			IFS='|' read -ra settle_line_array <<< "$line"
			settlment_file_name=${settle_line_array[0]}
			settlment_txn_count=${settle_line_array[2]}
			settlment_file_type=${settle_line_array[3]}

			if [[ -n "${settlement_summary["$settlment_file_type"]}" ]] 
			then
			  txn_count="${settlement_summary[$settlment_file_type]}";
			  txn_count=$(( txn_count + settlment_txn_count ))
			  settlement_summary+=(["$settlment_file_type"]="$txn_count")
			else
			  settlement_summary+=(["$settlment_file_type"]=$settlment_txn_count)
			fi
			total_settlment_txns=$(( total_settlment_txns + settlment_txn_count ))
		elif [[  $line == "Failed_emboss"* ]] ;then
			failed_emboss_cards_array+=("$line")
			failed_card_count=$((failed_card_count + 1))
		fi
	done < <(sed -n "${start_line_no},${end_line_no}p" $spool_file_name)

	success_percent=$(calculate_percentage $(( all_card_count - failed_card_count )) $all_card_count)
	failed_percent=$(calculate_percentage $failed_card_count $all_card_count)
	success_card_count=$(( all_card_count - failed_card_count ))
	
	for FILE_TYPE in "${!settlement_summary[@]}"; do
		o_txn_count=${settlement_summary[$FILE_TYPE]}
		if [[ $FILE_TYPE = "VISA BASE 2" ]]
		then
			total_visa_base2_txns=$(( total_visa_base2_txns + o_txn_count ))
			visa_settlement_percent=$(calculate_percentage $o_txn_count $total_settlment_txns) 
		else 
			master_settlement_percent=$(calculate_percentage $o_txn_count $total_settlment_txns) 
			total_master_ipm_txns=$(( total_master_ipm_txns + o_txn_count ))
		fi
	done
	#to avoid decimal point issue
	if [[ $visa_settlement_percent -ne 0 ]];then
		((master_settlement_percent++))
	fi
fi
#prepare the embosing files bar
build_emboss_bars

}

eod_graph_values=""
function get_eod_graph_details {
  percent_val_array=()
  for comp_pro_name in "${completed_process_array[@]}"; do
    IFS='|' read -ra process_graph_array <<< "$comp_pro_name"
    percent_val=${process_graph_array[9]}
    case $percent_val in
      [0-3]) percent_val=$(bc -l <<< "if ($percent_val + 40 > 100) 100 else $percent_val + 40") ;;
      [4-6]) percent_val=$(bc -l <<< "if ($percent_val + 50 > 100) 100 else $percent_val + 50") ;;
      [7-9]) percent_val=$(bc -l <<< "if ($percent_val + 60 > 100) 100 else $percent_val + 60") ;;
      [10-13]) percent_val=$(bc -l <<< "if ($percent_val + 70 > 100) 100 else $percent_val + 70") ;;
      *) percent_val=$(bc -l <<< "if ($percent_val + 75 > 100) 100 else $percent_val + 75") ;;
    esac
    percent_val_array+=("$percent_val")
  done
  eod_graph_values=$(IFS=','; echo "${percent_val_array[*]}")
  #echo $eod_graph_values
}

edw_trn_time=""
vcf_trn_time=""
gw_trn_time=""
function get_top_detail
{
	e_spool_file_name=$(ls -1 ${eod_spool_dir}/CTX.EOD.STAT*)
	mapfile -t edw_file_trn_arry < <(grep -h -E "^(edw_file_transfer)" $e_spool_file_name )
	edw_trn_time=$(echo "${edw_file_trn_arry[-1]}" | awk -F'|' '{split($2,a,","); print a[1]}' | awk '{print $2}')
	gw_trn_time=$(echo "${process_key_array["generateglposting:ANB"]}" | awk -F'|' '{print $3}' | awk -F'[ .]' '{print $2}' )
	vcf_trn_time=$(echo "${process_key_array["expvcf:ANB"]}" | awk -F'|' '{print $3}' | awk -F'[ .]' '{print $2}' )
}

fursan_html_str="";total_txn_miles_d_no=0;total_txn_miles_i_no=0;total_wel_miles_no=0;total_bon_miles_no=0;total_annul_miles_no=0
business_tab_body=""
function get_alfursan_detail
{
	line_count=$(awk -v start="fursan_failure{" -v end="fursan_failure}" '
    $0 ~ start { flag=1; next }
    $0 ~ end { flag=0 }
    flag { count++ }
    END { print count }
' "$spool_file_name")

# Check if the line count is greater than 0
	if [ "$line_count" -gt 0 ]; then
		if grep -q -e "fursan_failure{" -e  "fursan_failure}" $spool_file_name 
		then
			fursan_html_str+="<div id='myFocusfursanDiv' tabindex='-1'   class='fursan-main-container'>"
			fursan_html_str+="<div class='fursan-title'>Fursan Miles Failure</div>"
			fursan_html_str+="<div class='fursan-content-container'>"
			fursan_html_str+="<div class='fursan-left-container'>"
				fursan_html_str+="<div class='fursan-container'>"
					fursan_html_str+="<div class='fursan-header fursan-row'>"
						fursan_html_str+="<div class='fursan-cell fr-col-1'>Reference No</div>"
						fursan_html_str+="<div class='fursan-cell fr-col-2'>Membership_ID</div>"
						fursan_html_str+="<div class='fursan-cell fr-col-3'>Error Detail</div>"
					fursan_html_str+="</div>"
			f_start_line_no=$(grep -n "fursan_failure{" $spool_file_name | cut -d: -f1 | awk '{print $1 + 1}')
			f_end_line_no=$(grep -n "fursan_failure}" $spool_file_name | cut -d: -f1  | awk '{print $1 - 1}')
			echo $f_start_line_no $f_end_line_no
					fursan_html_str+="<div class='fursan-body'>"
			while IFS= read -r lines_val;do
				#echo $lines_val
				d_input_points=$(echo $lines_val | sed 's/.*"inputPoints":"\([^"]*\)".*/\1/g')  
				i_input_points=$(echo $lines_val | sed 's/.*"bonusMileage1":"\([^"]*\)".*/\1/g')  
				bonus_mile=$(echo $lines_val | sed 's/.*"bonusMileage2":"\([^"]*\)".*/\1/g')  
				welcome_mile=$(echo $lines_val | sed 's/.*"bonusMileage3":"\([^"]*\)".*/\1/g')  
				ann_adj_cam_mile=$(echo $lines_val | sed 's/.*"bonusMileage4":"\([^"]*\)".*/\1/g') 
				
				message_str="Failed Sending AlFursan "
				if [[ $d_input_points -gt 0 ]];then
					((total_txn_miles_d_no++))
					message_str+=" Domestic Transaction Miles of $total_txn_miles_d_no "
				elif [[ $i_input_points -gt 0 ]];then
					((total_txn_miles_i_no++))
					message_str+=" International Transaction Miles of $total_txn_miles_i_no "
				elif [[ $bonus_mile -gt 0 ]];then
					((total_bon_miles_no++))
					message_str+=" Bonus Miles of $bonus_mile"
				elif [[ $welcome_mile -gt 0 ]];then
					((total_wel_miles_no++))
					message_str+=" Welcome Miles of $total_wel_miles_no"
				elif [[ $ann_adj_cam_mile -gt 0 ]];then
					((total_annul_miles_no++))
					message_str+=" Anniversary/Adjustment Miles of $total_annul_miles_no"
				fi
				
				trn_no=$(echo $lines_val | sed 's/.*"trnNo":"\([^"]*\)".*/\1/g')  
				membership_id=$(echo $lines_val | grep -oP '(?<=Membership_ID=)\d+')
				
				fursan_html_str+="<div class='fursan-row'>"
					fursan_html_str+="<div class='fursan-cell fr-col-1'>${trn_no}</div>"
					fursan_html_str+="<div class='fursan-cell fr-col-2'>${membership_id}</div>"
					fursan_html_str+="<div class='fursan-cell fr-col-3'>${message_str}</div>"
				fursan_html_str+="</div>"
			done < <(sed -n "${f_start_line_no},${f_end_line_no}p" $spool_file_name)
					fursan_html_str+="</div>"
				fursan_html_str+="</div>"
			fursan_html_str+="</div>"
			
			fursan_html_str+="<div class='fursan-right-container'>"
					fursan_html_str+="<div class='fursan-bigWrapper'>"
						fursan_html_str+="<div class='fursan-donutWrapper'>"
							fursan_html_str+="<div class='fursan-donutTarget fursan-donut'></div>"
						fursan_html_str+="</div>"
		  
						fursan_html_str+="<div class='fursan-legendWrapper' style='clear: both; float: none; margin: 0 auto;'>"
							fursan_html_str+="<ul class='fursan-donutTarget legend'>"
								fursan_html_str+="<li> <em>Transaction Domestic</em> <span>${total_txn_miles_d_no}</span> </li>"
								fursan_html_str+="<li><em>Transaction International</em><span>${total_txn_miles_i_no}</span></li>"
								fursan_html_str+="<li> <em>Bounus</em> <span>${total_bon_miles_no}</span> </li>"
								fursan_html_str+="<li><em>Welcome</em><span>${total_wel_miles_no}</span></li>"
								fursan_html_str+="<li><em>Anniversary</em><span>${total_annul_miles_no}</span></li>"
							fursan_html_str+="</ul>"
						fursan_html_str+="</div>"
					fursan_html_str+="</div>"
				fursan_html_str+="</div>"
				fursan_html_str+="</div>"
			fursan_html_str+="</div>"
		fi
		
		all_failure_count=$((total_txn_miles_d_no + total_txn_miles_i_no + total_bon_miles_no + total_wel_miles_no + total_annul_miles_no))
		if [[ ! -z $fursan_html_str ]];then
			business_tab_body+="<div class='shadow-box box-O'>"
			business_tab_body+="<div class='header'>Business</div>"
			business_tab_body+="<div class='detail' onclick='focusOnfursanDiv()'>${all_failure_count} alert(s)</div>"
			business_tab_body+="</div>"
		fi
	fi
}

oper_html_body=""
operation_tab_body=""
total_ops_alerts=0
function prepare_operation_detail
{
	if [[ $failed_card_count -gt 0 ]];then
		oper_html_body+="<div id='oops-popup' class='ops-popup'>"
		oper_html_body+="<div class='ops-popup-header'>"
		oper_html_body+="<h2>Operation Alerts</h2>"
		oper_html_body+="<button class='ops-close-button' onclick='opsClosePopup()'>×</button>"
		oper_html_body+="</div>"
		oper_html_body+="<div class='ops-popup-body' style='max-height: 300px; overflow-y: auto;'>"
		oper_html_body+="<h3>Embossing Failures</h3>"
		oper_html_body+="<ul class='ops-alert-list'>"
		for failed_emb_name in "${failed_emboss_cards_array[@]}"; do
			IFS='|' read -ra emb_f_array <<< "$failed_emb_name"
			pan_val=${emb_f_array[1]}
			failed_reason_val=${emb_f_array[2]}
			if [[ -n $failed_reason_val ]];then
				oper_html_body+="<li class='ops-alert ops-alert-error'>"
					oper_html_body+="<span class='ops-alert-message'>$pan_val &nbsp;&nbsp;: <font color='red'>$failed_reason_val</font></span>"
				oper_html_body+="</li>"
			fi
			((total_ops_alerts++))
		done
		oper_html_body+="</ul>"
		oper_html_body+="</div>"
		oper_html_body+="<div class='ops-popup-footer'>"
		oper_html_body+="<button class='ops-button' onclick='opsClosePopup()'>Close</button>"
		oper_html_body+="</div>"
		oper_html_body+="</div>"
		oper_html_body+="<div id='oops-overlay' class='ops-overlay' onclick='opsClosePopup()'></div>"
	fi
	
	if [[ ! -z $oper_html_body ]];then
		operation_tab_body+="<div class='shadow-box box-O'>"
		operation_tab_body+="<div class='header'>OPERATION</div>"
		operation_tab_body+="<div class='detail' onclick='opsOpenPopup()'>${total_ops_alerts} alert(s)</div>"
		operation_tab_body+="</div>"
	fi
}

total_alerts=0
logs_alerts_body_str=""
function add_alerts
{
	alert_data=$1
	logs_alerts_body_str+="<div class='alters-container'>"
	#logs_alerts_body_str+="<div class='alerts-header'>ALERTS</div>"
	random_color_indx=$(( RANDOM % color_code_arr_len ))
	random_color=${color_code_arry[$random_color_indx]}
	logs_alerts_body_str+="<div class='alerts-content'><div class='alert-entry'><span style='color: ${random_color};'>${alert_data}</span></div></div>"
	logs_alerts_body_str+="</div>"
}

dashboard_dir=/ctxdata/anb/app_monitoring/spool/
dashbaord_file="ctx_eod_dashbord"
dashbaord_file_extn=".html"
ctx_eod_dashbord_file=${dashboard_dir}${dashbaord_file}${dashbaord_file_extn}
#remove the olf file if exsist
if [[ -f $ctx_eod_dashbord_file ]]
then
	rm -r $ctx_eod_dashbord_file
fi
function prepare_eod_dashboard
{
	echo "preparing dasboard begin"
	EOD_DASHBOARD_BODY=$(cat <<EOF >$ctx_eod_dashbord_file
	<html lang='en'>
	<head>
		<meta charset='UTF-8'>
		<meta name='viewport' content='width=device-width, initial-scale=1.0'>
		${meta_refresh_str}
		<title>EOD of day Report</title>
		<style>
			body {
				margin: 0;
				padding: 0;
				background-image: linear-gradient(to top right, #28b8d5, #020344);
				font-family: 'Segoe UI', Tahoma, Geneva, Verdana, sans-serif;
				overflow-x: hidden;
			}

			.row1 {
				display: flex;
				height: 300px;
				border-top: none;
				/* border-bottom: 1px solid #ccc; */
			}
		
			.row1 .col1 {
				width: 100%;
				display: flex;
				flex-direction: column;
				height: 100%; 
				display: flex; 
				flex-direction: column;
			}
		
			.row3 {
				padding: 20px;
				height: 500px;
			}
			
			.row4 {
				padding: 20px;
				height: 500px;
			}
			
			.curved-container {
				padding: 20px;
				border-radius: 20px;
				height: 450px;
				border: 2px solid;
				border-image-source: linear-gradient(to bottom left, #1F4E78, #4E1164);
				border-image-slice: 1;
				background-color: transparent;
				box-shadow: 
				0px 0px 10px rgba(0, 0, 0, 0.2),
				0px 0px 20px rgba(0, 0, 0, 0.1),
				inset 0px 0px 10px rgba(0, 0, 0, 0.1);
			}
			
			.split-column {
				display: flex;
				height: 240px; /* Set a specific height */
				 margin-top: 2px; 
			}

			.v-bar-section {
				width: 30%;
				display: flex;
				flex-direction: column;
				justify-content: space-between;
				margin-right: 3px;
				margin-left: 2px;
				margin-top: 10px;
				box-shadow: 0 0 10px rgba(0, 0, 0, 0.2);
				border-radius: 10px;
			}

			.settlement-section {
				width: 23%;
				display: flex;
				flex-direction: column;
				justify-content: center;
				align-items: center;
				margin-right: 3px;
				margin-left: 3px;
				margin-top: 3px;
				box-shadow: 0 0 10px rgba(0, 0, 0, 0.2);
				border-radius: 10px;
			 }

			.h-bar-section {
				width: 27%;
				display: flex;
				flex-direction: column;
				justify-content: space-between;
				margin-left: 16px;
				margin-top: 10px;
				box-shadow: 0 0 10px rgba(0, 0, 0, 0.2);
				border-radius: 10px;
			}
			
			.multi-analyser-container {
				width: 20%;
				height: 100%; /* or a fixed height */
				display: grid;
				grid-template-rows: 10% 70% 20%;
			}
			
			.multi-analyser-container > div {
				width: 100%;
			}

			.gradient-bar {
				height: 10px;
				width: 98%;
				margin: 0 auto;
				background-image: linear-gradient(to right, #550964, #90EE90, #0071BC);
				border-radius: 5px;
				margin-top: 38px; /* Add top margin */
			}

			.bar-main-container {
				padding: 0;
				margin-top: 20px;
				height: 100%;
				display: flex;
				flex-direction: column;
				justify-content: space-between;
			}

			.h-bar-sub-container {
				flex-grow: 1;
				margin-bottom: 5px;
				display: flex;
				align-items: center;
			}

			.h-bar {
				padding: 3px 0;
				color: #fff;
				text-align: center;
				border-radius: 5px 0 0 5px;
				font-size: 14px;
				line-height: 13px; /* Center the text vertically */
			}

			.h-bar-label {
				font-size: 12px;
				/*font-weight: bold;*/
				margin-left: 10px;
				color: #fff;
			}

			.process-container {
				display: flex;
				justify-content: space-between;
				width: 100%;
				margin-bottom: 5px; /* add this line */
			}
			
			.process-box {
				background: linear-gradient(135deg, #f7f7f7, #f0f0f0);
				border: 1px solid #ddd;
				border-radius: 10px;
				padding: 10px;
				width: 30%;	
				box-shadow: 0 0 10px rgba(0, 0, 0, 0.1), 0 0 20px rgba(0, 0, 0, 0.05) inset, 0 0 15px rgba(0, 0, 0, 0.2) inset, 0 0 30px rgba(0, 0, 0, 0.1);
				margin: 10px;
			}

			.process-box.blink {
				animation: blink 1s infinite;
			}
			
			@keyframes blink {
				0% {
					border-color: #ff0000;
					box-shadow: 0 0 10px rgba(255, 0, 0, 0.2), 0 0 20px rgba(255, 0, 0, 0.1) inset, 0 0 15px rgba(255, 0, 0, 0.3) inset, 0 0 30px rgba(255, 0, 0, 0.2);
				}
				50% {
					border-color: #ddd;
					box-shadow: 0 0 10px rgba(0, 0, 0, 0.1), 0 0 20px rgba(0, 0, 0, 0.05) inset, 0 0 15px rgba(0, 0, 0, 0.2) inset, 0 0 30px rgba(0, 0, 0, 0.1);
				}
				100% {
					border-color: #ff0000;
					box-shadow: 0 0 10px rgba(255, 0, 0, 0.2), 0 0 20px rgba(255, 0, 0, 0.1) inset, 0 0 15px rgba(255, 0, 0, 0.3) inset, 0 0 30px rgba(255, 0, 0, 0.2);
				}
			}
			
			.process-box h2 {
				margin-top: 0;
				font-size: 14px;
			}
		
			.process-details-container {
				display: flex;
				justify-content: space-between;
				align-items: center;
			}
			
			.process-details {
				width: 60%;
			}
			
			.process-total-time {
				color: red;
			}

			.process-details p {
				font-size: 12px;
			}

			.graph {
				position: relative;
				height: 10px;
				width: 100%;
				background-color: #ccc;
				border-radius: 5px;
				overflow: hidden;
			}
			
			.progress {
				height: 100%;
				background-color: #4CAF50;
			}

			.progress.high-time {
				background-color: #ff0000;
			}
			
			.v-bar-container {
				display: flex;
				align-items: flex-end;
				height: 250px;
				padding: 20px;
				margin-bottom: 15px;
			}
			
			.v-bar {
				width: 60px;
				margin-right: 20px;
				border-radius: 5px 5px 0 0;
				position: relative;
			}
			
			.v-bar-label-top {
				position: absolute;
				top: -20px;
				left: 50%;
				transform: translateX(-50%);
				font-size: 12px;
				/*font-weight: bold; */
				color: #fff;
			}
			
			.v-bar-label-bottom {
				position: absolute;
				bottom: -20px;
				left: 50%;
				transform: translateX(-50%);
				font-size: 12px;
				/*font-weight: bold;*/
				color: #fff;
			}

			/* Add media query to minimize width on smaller screens */
			@media (max-width: 768px) {
				.v-bar {
					width: 40px;
					margin-right: 10px;
				}
				.v-bar-label-top, .v-bar-label-bottom {
					font-size: 12px;
				}
			}

			@media (max-width: 480px) {
				.v-bar {
					width: 30px;
					margin-right: 5px;
				}
			
				.v-bar-label-top, .v-bar-label-bottom {
					font-size: 10px;
				}
			}

			.eod-ctx-line-graph {
				width: 300px;
				height: 200px;
				padding: 0;
				margin: 0;
				border: none;
			}

			.pro-stat-graph-container {
				display: flex;
				align-items: flex-end;
				width: 50px;
				height: 80px;
				margin: 20px auto;
				border: 0px solid #ccc;
			}
			
			.pro-stat-bar-container {
				display: flex;
				flex-direction: column;
				align-items: center;
				justify-content: flex-end;
				margin: 0;
				height: 100%;
				padding: 0 2px;
			}
			.pro-stat-bar {
				width: 18px;
				border-radius: 1px 1px 0 0;
			}
			.pro-stat-value {
				font-size: 10px;
				margin-top: 1px;
				font-weight: bold;
			}
			
			.not-avail-icon-container {
				text-align: center;
				font-size: 14px;
				color: #ff9900;
			}
			.not-avail-icon-container span {
				font-size: 50px;
			}
			
			.total-time-timer {
				display: flex;
				flex-direction: column;
				align-items: center;
			}
			
			.total-time-timer-icon-green {
				font-size: 48px;
				color: #00cc00;
			}
			
			.total-time-timer-icon-red {
				font-size: 48px;
				color: #ff0000;
			}
			
			.total-time-timer-text {
				font-size: 13px;
				margin-top: 10px;
				color: #ff0000;
			}
			
			.g-pro-progress-style {
				position: relative;
				display: inline-block;
				padding: 3px;
				text-align: center;
				margin-top:1px;
			}
			
			.g-pro-label {
				font-size: 10px;
				margin-bottom:4px;
				color: #ffffff;
			}
			
			.g-pro-barOverflow {
				 position: relative;
				  width: 80px;
				  height: 40px;
				  margin-bottom: 3px;
				  overflow: hidden;
			}
			
			.g-pro-bar-semi-circle {
				position: absolute;
				top: 0;
				left: 0;
				width: 80px;
				height: 80px;
				border-radius: 50%;
				box-sizing: border-box;
				border: 10px solid #abb2b9;
				border-bottom-color: #27ae60;
				border-right-color: #27ae60;
				transform: rotate(72deg);
			}
			
			.g-pro-percentage-label {
				position: absolute;
				top: 25px;
				left: 0;
				width: 80px;
				text-align: center;
				font-size: 12px;
				color: #ffffff;
			}
			
			.cur-pro-gauge-needle {
				position: absolute;
				bottom: 5px;
				left: 50%;
				width: 3px;
				height: 40px;
				background-color: #ffff1a;
				transform-origin: bottom center;
				transform: translateX(-50%) rotate(var(--needle-rotation, 0deg));
				z-index: 3;
				transition: transform 0.5s ease-out;
			}
			
			.g-pro-percentage-loader-container {
				display: flex;
				flex-direction: column;
				align-items: center;
			}
			
			.g-pro-percentage-loader {
				width: 50px;
				height: 50px;
				border-radius: 50%;
				border: 8px solid rgba(0, 0, 0, 0.1);
				border-top-color: #3498db;
				animation: ctx-pro-status-spin 1s linear infinite;
				position: relative;
				top: 35px;
			}

			.g-pro-percentage-loader.completed {
				border-color: #2ecc71;
				animation: none;
			}

			.g-pro-percentage-loader.completed::after {
				content: '\2713';
				font-size: 20px;
				color: #2ecc71;
				position: absolute;
				top: 50%;
				left: 50%;
				transform: translate(-50%, -50%);
			}

			.process-container-wrapper {
				width: 100%;
				padding: 10px;
				overflow-y: auto;
				scrollbar-width: thin;
				/* scrollbar-width: none; */ /* Add this line */
				scrollbar-color: #3498db transparent; /* Change track color to transparent */
				margin: -15px 20px 20px 1px; /* top, right, bottom, left */
			}

			.process-container-wrapper::-webkit-scrollbar {
				width: 8px;
				background-color: transparent; /* Make scrollbar background transparent */
			}

			.process-container-wrapper::-webkit-scrollbar-track {
				background-color: transparent; /* Make track background transparent */
			}

			.process-container-wrapper::-webkit-scrollbar-thumb {
				background: #3498db;
				border-radius: 10px;
			}

			.process-container-wrapper::-webkit-scrollbar-thumb:hover {
				background: #2ecc71;
			}
			
			.logs-alter-container {
				width: 25%;
				padding: 20px;
				height: 400px;
				overflow-y: auto;
				background-color: #2b2b2b;
				color: #fff;
				font-family: monospace;
				box-sizing: border-box;
				scrollbar-width: none; /* Add this line */
				display: none;
				position: relative;
			}
			
			.header-container {
				padding: 2px;
				height: 73px;
				display: flex;
				justify-content: space-between;
				align-items: center;
				border-bottom: 1px solid #ccc;
				width: 100%;
			}
			
			.header-detail-container {
				width: 33.33%;
				flex: 1;
				padding-top: 5px;
				display: flex;
				flex-direction: column;
				height: 100%;
			}
			
			.eod-alert-container{
				width: 33.33%;
				border-radius: 15px;
				height: 100%;
				display: flex;
				align-items: center;
				justify-content: center;
				flex-direction: column;
			}
			
			.current-process-container {
				width: 33.33%;
				border-radius: 15px;
				height: 100%;
				display: flex;
				align-items: center;
				justify-content: center;
				
			}

			.graph-container {
				width: 100%;
				flex: 1;
				padding-top: 5px;
				display: flex;
				flex-direction: column;
				height: 100%;
			}
			
			.graph-wrapper {
				width: 100%;
				text-align: center;
				padding: 0px;
				border-radius: 5px;
				font-family: 'Segoe UI', Tahoma, Geneva, Verdana, sans-serif;
				height: 100%;
				display: flex;
				flex-direction: column;
			}

			.eod-ctx-line-graph {
				flex: 1;
				width: 100%;
				position: relative;
				height: 80%;
			}

			.graph-canvas {
				width: 100%;
				height: 100%;
			}

			.graph-label {
				position: absolute;
				top: 5px;
				left: 10px;
				font-size: 12px;
				color: #fff;
			}

			.ctx-pro-status-label-wrapper {
				display: flex;
				flex-direction: column;
				align-items: center;
				margin-right: 5px;
				justify-content: center;
				width:30%;
			}
			
			.progress-container {
				display: flex;
				flex-direction: column;
				align-items: flex-start;
				flex-grow: 1;
				justify-content: flex-end;
				padding-bottom: 1px;
				width: 70%;
			}
			
			.ctx-pro-status-loader-label-left {
				font-size: 15px;
				font-weight: bold;
				color: #fff;
				display: block;

			}

			.ctx-pro-status-label-bottom {
				font-size: 14px;
				color: #fff;
				font-weight: bold;
			}
			
			.progress-container label {
				margin-bottom: -5px; 
				color:#fff;
			}
			
			.progress-container .g-pro-label {
				position: relative;
				top: -10px; 
			}
			
			.ctx-pro-status-label-name {
				font-size: 12px;
				color: #fff;
			}

			@keyframes ctx-pro-status-spin {
			  0% {
				transform: rotate(0deg);
			  }
			  100% {
				transform: rotate(360deg);
			  }
			}
				
			.v-bar-caption {
				text-align: center;
				font-size: 13px;
				font-weight: bold;
				color: #ffffff;
				margin-bottom: 20px;
				text-shadow: 1px 1px 2px rgba(0, 0, 0, 0.1);
				letter-spacing: 1px;
			}
			
			.header-title {
				font-size: 18px;
				font-weight: bold;
				color: #ffffff;
				text-transform: uppercase;
				letter-spacing: 1px;
			}

			.header-date {
				font-size: 14px;
				color: #999;
				font-style: italic;
				margin-top: 5px;
			}

			.v-high-bar-caption {
				text-align: left;
				font-size: 13px;
				font-weight: bold;
				color: #ffffff;
				margin-top: 10px;
				text-shadow: 1px 1px 2px rgba(0, 0, 0, 0.1);
				letter-spacing: 1px;
			}

			.blink-bar-animation {
				animation: blink-bar-animation 1s infinite;
			}

			@keyframes blink-bar-animation {
			  0% {
				opacity: 1;
			  }
			  50% {
				opacity: 0.5;
			  }
			  100% {
				opacity: 1;
			  }
			}

			.settle-chart-container {
				display: flex;
				flex-direction: column;
				align-items: center;
				gap: 2px; 
				width: fit-content;
				margin: 3px auto; 
			}

			.settle-donut-chart {
				width: 150px;
				height: 150px;
				border-radius: 50%;
				background: conic-gradient(
					rgba(76, 175, 80, 0.7) 0% ${visa_settlement_percent}%, 
					rgba(255, 193, 7, 0.7) ${visa_settlement_percent}% 100% 
				);
				position: relative;
				display: flex;
				align-items: center;
				justify-content: center;
				box-shadow: 0px 8px 20px rgba(0, 0, 0, 0.3); 
				border: 2px solid rgba(255, 255, 255, 0.2); 
			}

			.settle-center-text {
				position: absolute;
				background-color: rgba(255, 255, 255, 0.6);
				backdrop-filter: blur(5px);
				width: 80px;
				height: 80px;
				border-radius: 50%;
				display: flex;
				align-items: center;
				justify-content: center;
				font-size: 12px;
				font-weight: bold;
				color: #333;
				box-shadow: inset 0px 2px 8px rgba(0, 0, 0, 0.15);
			}

			.settle-label {
				font-size: 13px;
				color: rgba(51, 51, 51, 0.8);
				text-align: center;
			}

			.settle-bottom-labels {
				display: flex;
				flex-direction: column;
				align-items: center;
				gap: 2px;
				margin-top: 3px;
			}

			.settle-category-a,
			.settle-category-b {
				padding: 6px 12px;
				border-radius: 8px;
				width: fit-content;
				box-shadow: 0px 3px 8px rgba(0, 0, 0, 0.15);
			}

			.settle-category-a {
				background-color: rgba(76, 175, 80, 0.2);
				font-size: 13px;
				font-weight: bold;
				color: #ffffff;
				border: 1px solid rgba(76, 175, 80, 0.4);
			}

			.settle-category-b {
				background-color: rgba(255, 193, 7, 0.2);
				font-size: 13px;
				font-weight: bold;
				color: #ffffff;
				border: 1px solid rgba(255, 193, 7, 0.4);
			}

			.cur-pro-gauge-container {
				position: relative;
				width: 80px;
				height: 40px;
				border: 15px solid rgb(26, 198, 255);
				border-top-left-radius: 100px;
				border-top-right-radius: 100px;
				border-bottom: none;
				margin: 10px auto;
				background-color: transparent;
				overflow: hidden; 
			}
   
			.cur-pro-gauge-container::before {
				content: '';
				position: absolute;
				bottom: 0;
				left: 0;
				width: 100%;
				height: 100%;
				background: linear-gradient(
				to right,
				#34C759 var(--fill-percentage, 50%), 
				black var(--fill-percentage, 50%)    
				);
				transform-origin: bottom center;
				transform: rotate(calc(var(--needle-rotation, 0deg) - 90deg)); 
				z-index: 1; 
				transition: transform 0.5s ease-out; 
			}

			.cur-pro-gauge-center {
				position: absolute;
				bottom: 0;
				left: 50%;
				transform: translateX(-50%);
				width: 20px;
				height: 20px;
				border-radius: 50%;
				background-color: #000;
				z-index: 2;
				box-shadow: 0px 2px 5px rgba(0, 0, 0, 0.3);
			}

			#chart {
				width: 100%;
				height: 100%;
				border: none;
				box-shadow: 0 0 10px rgba(0, 0, 0, 0.1);
				border-radius: 10px;
			}

			#chart2 {
				width: 100%;
				height: 100%;
				border: none;
				box-shadow: 0 0 10px rgba(0, 0, 0, 0.1);
				border-radius: 10px;
				margin-top: 10px;
			}

			.m-antly-area {
				filter: drop-shadow(0 0 10px rgba(0, 0, 0, 0.2));
			}

			.m-antly-line {
				stroke-width: 3;
				fill: none;
				stroke-linecap: round;
				stroke-linejoin: round;
				filter: drop-shadow(0 0 10px rgba(0, 0, 0, 0.2));
			}

			.alters-container {
			  width: 100%;
			  padding: 5px;
			  height: 100%;
			  overflow-y: auto;
			  color: #fff;
			  box-sizing: border-box;
			  scrollbar-width: none;
			  display: none;
			  position: relative;
			  font-size: 14px;
			}

			.alters-container.active {
			  display: block;
			  animation: slideIn 1s;
			}

			@keyframes slideIn {
			  from {
				transform: translateY(-100%);
			  }
			  to {
				transform: translateY(0);
			  }
			}

			.alters-container.inactive {
			  animation: slideOut 1s;
			}

			@keyframes slideOut {
			  from {
				transform: translateY(0);
			  }
			  to {
				transform: translateY(-100%);
			  }
			}

			.alters-container::-webkit-scrollbar {
			  display: none;
			}

			.alters-container::-webkit-scrollbar-track {
			  background: transparent;
			}

			.alters-container::-webkit-scrollbar-thumb {
			  background: #66d9ef;
			  border-radius: 10px;
			}

			.alters-container::-webkit-scrollbar-thumb:hover {
			  background: #4CAF50;
			}

			.alerts-header {
				padding-bottom: 10px;
				border-bottom: 1px solid #4b4b4b;
				text-align: center;
			}

			.alerts-content {
				padding-top: 10px;
				word-wrap: break-word;
				font-size: 14px;
			}

			.alert-entry {
				margin-bottom: 15px;
			}

			.alert-info {
				color: #66d9ef;
			}

			.alert-warning {
				color: #f1c40f;
			}

			.alert-error {
				color: #e74c3c;
			}
			
			.proc-donut-chart {
				position: relative; width: 100px; height: 100px; border-radius: 50%; background-image: conic-gradient(#4CAF50 0% 60%, #ff0000 60% 100%); box-shadow: inset 0 0 0 2px #fff;
			}
			
			.proc-inner-circle {
				position: absolute; top: 50%; left: 50%; transform: translate(-50%, -50%); width: 60px; height: 60px; border-radius: 50%; background-color: #fff;
			}
			
			.proc-chart-text {
				position: absolute; top: 50%; left: 50%; transform: translate(-50%, -50%); font-size: 12px; text-align: center;
			}

			.progress-text {
				font-size: 13px;
				font-weight: normal;
				color: #fff;
				margin-left: 10px;
			}

			.progress-text .detail {
				font-size: 13px;
				font-weight: normal;
			}
						
			.shadow-box {
			  width: 10%;
			  padding: 10px;
			  border-radius: 10px;
			  box-shadow: 0 0 10px rgba(0, 0, 0, 0.1);
			  margin-right: 10px;
			  display: flex;
			  flex-direction: column;
			  justify-content: center;
			  align-items: center;
			  flex: 1;
			  min-width: 100px; /* or flex-basis: 100px; */
			  /* other styles */
			}

			.box-1 {
			  background-color: #B8E6FE;
			}

			.box-O {
			  background-color: #B8E6FE;
			  animation: zoom 0.5s infinite;
			}
			
			@keyframes heartbeat {
			  0% {
				transform: scale(1);
				border-color: red;
			  }
			  50% {
				transform: scale(1.1);
				border-color: #ff3333;
				box-shadow: 0 0 10px rgba(255, 0, 0, 0.5);
			  }
			  100% {
				transform: scale(1);
				border-color: red;
			  }
			}

			@keyframes swing {
			  0% {
				transform: rotate(0);
			  }
			  50% {
				transform: rotate(10deg);
			  }
			  100% {
				transform: rotate(0);
			  }
			}

			@keyframes pulse-border {
			  0% {
				border-color: #333;
			  }
			  50% {
				border-color: #666;
			  }
			  100% {
				border-color: #333;
			  }
			}

			@keyframes fade {
			  0% {
				opacity: 0;
			  }
			  50% {
				opacity: 1;
			  }
			  100% {
				opacity: 0;
			  }
			}


			@keyframes spin {
			  0% {
				transform: rotate(0);
			  }
			  100% {
				transform: rotate(360deg);
			  }
			}

			@keyframes bounce {
			  0% {
				transform: translateY(0);
			  }
			  50% {
				transform: translateY(-20px);
			  }
			  100% {
				transform: translateY(0);
			  }
			}

			@keyframes flip {
			  0% {
				transform: rotateY(0);
			  }
			  50% {
				transform: rotateY(180deg);
			  }
			  100% {
				transform: rotateY(360deg);
			  }
			}

			@keyframes rotate {
			  0% {
				transform: rotate(0);
			  }
			  100% {
				transform: rotate(360deg);
			  }
			}

			@keyframes zoom {
			  0% {
				transform: scale(1);
			  }
			  50% {
				transform: scale(1.2);
			  }
			  100% {
				transform: scale(1);
			  }
			}

			@keyframes slide {
			  0% {
				transform: translateX(0);
			  }
			  50% {
				transform: translateX(20px);
			  }
			  100% {
				transform: translateX(0);
			  }
			}

			@keyframes pulse {
			  0% {
				transform: scale(1);
			  }
			  50% {
				transform: scale(1.1);
			  }
			  100% {
				transform: scale(1);
			  }
			}

			@keyframes flash {
			  0% {
				background-color: #fff;
			  }
			  50% {
				background-color: #ff0;
			  }
			  100% {
				background-color: #fff;
			  }
			}

			@keyframes bounce {
			  0% {
				transform: translateY(0);
			  }
			  50% {
				transform: translateY(-10px);
			  }
			  100% {
				transform: translateY(0);
			  }
			}
			
			.box-2 {
			  background-color: #74D4FF;
			}

			.box-3 {
			  background-color: #21BCFF;
			}

			.box-4 {
			  background-color: #2984D1;
			}
			
			.shadow-box:last-child {
			  margin-right: 0;
			}

			.shadow-box .header {
			  /*font-weight: bold;*/
			  font-size: 12px;
			}

			.shadow-box .detail {
			  font-size: 12px;
			}
			
			
			.tooltip .tooltiptext {
			  visibility: hidden;
			  width: 120px;
			  background-color: black;
			  color: #fff;
			  text-align: center;
			  padding: 5px 0;
			  border-radius: 6px;
			  position: absolute;
			  z-index: 1;
			  font-size: 10px;
			}

			
			.tooltip:hover .tooltiptext {
			  visibility: visible;
			}
			
			#popup {
				display: none;
				position: fixed;
				top: 50%;
				left: 50%;
				transform: translate(-50%, -50%);
				background-color: #fff;
				padding: 20px;
				border: 1px solid #ddd;
				border-radius: 10px;
				box-shadow: 0 0 10px rgba(0, 0, 0, 0.2);
				z-index: 2;
				width: 500px;
				text-align: center;
			}

			#popup-header {
			  background-color: #f0f0f0;
			  padding: 5px 10px; /* Reduced padding */
			  border-bottom: 1px solid #ddd;
			}

			#popup-header h2 {
			  margin: 0; /* Remove default margin */
			  font-size: 16px; /* Adjust font size if needed */
			}

			#popup-body {
				padding: 20px;
				max-height: 300px;
				overflow-y: auto;
			}
			
			#popup-body p {
				font-size: 13px;
			}
			
			#popup-footer {
				padding: 10px;
			}

			#overlay {
				display: none;
				position: fixed;
				top: 0;
				left: 0;
				width: 100%;
				height: 100%;
				background-color: rgba(0, 0, 0, 0.5);
				z-index: 1;
			}
			
			#oper-popup {
				display: none;
				position: fixed;
				top: 50%;
				left: 50%;
				transform: translate(-50%, -50%);
				background-color: #fff;
				padding: 20px;
				border: 1px solid #ddd;
				border-radius: 10px;
				box-shadow: 0 0 10px rgba(0, 0, 0, 0.2);
				z-index: 2;
				width: 500px;
				text-align: center;
			}

			#oper-popup-header {
			  background-color: #f0f0f0;
			  padding: 5px 10px; /* Reduced padding */
			  border-bottom: 1px solid #ddd;
			}

			#oper-popup-header h2 {
			  margin: 0; /* Remove default margin */
			  font-size: 16px; /* Adjust font size if needed */
			}

			#oper-popup-body {
				padding: 20px;
				max-height: 300px;
				overflow-y: auto;
			}
			
			#oper-popup-body p {
				font-size: 13px;
			}
			
			#oper-popup-footer {
				padding: 10px;
			}

			#oper-overlay {
				display: none;
				position: fixed;
				top: 0;
				left: 0;
				width: 100%;
				height: 100%;
				background-color: rgba(0, 0, 0, 0.5);
				z-index: 1;
			}
			
			.ops-popup {
			  display: none;
			  position: fixed;
			  top: 50%;
			  left: 50%;
			  transform: translate(-50%, -50%);
			  background-color: #fff;
			  padding: 20px;
			  border: 1px solid #ddd;
			  border-radius: 10px;
			  box-shadow: 0 0 10px rgba(0, 0, 0, 0.2);
			  z-index: 2;
			  width: 500px;
			}
			
			.ops-popup-header {
			  display: flex;
			  justify-content: space-between;
			  align-items: center;
			  border-bottom: 1px solid #ddd;
			  padding-bottom: 10px;
			}

			.ops-close-button {
			  background-color: transparent;
			  border: none;
			  font-size: 24px;
			  cursor: pointer;
			}

			.ops-popup-body {
			  padding: 20px 0;
			}

			.ops-alert-list {
			  list-style: none;
			  padding: 0;
			  margin: 0;
			}

			.ops-alert {
			  padding: 5px;
				border-bottom: 1px solid #ddd;
			  display: flex;
			  align-items: center;
			}

			.ops-alert-icon {
			  font-size: 24px;
			  margin-right: 10px;
			}

			.ops-alert-success {
			  background-color: #dff0d8;
			  border-left: 5px solid #8bc34a;
			}

			.ops-alert-success .ops-alert-icon {
			  color: #8bc34a;
			}

			.ops-alert-warning {
			  background-color: #fcf8e3;
			  border-left: 5px solid #f7dc6f;
			}

			.ops-alert-warning .ops-alert-icon {
			  color: #f7dc6f;
			}

			.ops-alert-error {
			  background-color: #f2dede;
			  border-left: 5px solid #e74c3c;
			}

			.ops-alert-error .ops-alert-icon {
			  color: #e74c3c;
			}

			.ops-alert-info {
			  background-color: #d9edf7;
			  border-left: 5px solid #5bc0de;
			}

			.ops-alert-info .ops-alert-icon {
			  color: #5bc0de;
			}

			.ops-popup-footer {
			  padding-top: 10px;
			  border-top: 1px solid #ddd;
			  text-align: right;
			}

			.ops-button {
			  padding: 10px 20px;
			  border: none;
			  border-radius: 5px;
			  cursor: pointer;
			  background-color: #4CAF50;
			  color: #fff;
			}

			.ops-overlay {
			  display: none;
			  position: fixed;
			  top: 0;
			  left: 0;
			  width: 100%;
			  height: 100%;
			  background-color: rgba(0, 0, 0, 0.5);
			  z-index: 1;
			}
			
			  .shadow-box:hover {
				cursor: pointer; 
			  }
			  
			  .eod-start-datetime {
			text-align: center;
			color: #ecf0f1;
			
			
		}
		.eod-start-date {
			font-size: 15px;
			margin-bottom: 5px;
			font-weight: 200;
			letter-spacing: 2px;
		}
		.eod-start-time {
			font-size: 15px;
			font-weight: bold;
			letter-spacing: 5px;
		}
	

		.eod-end-datetime {
			text-align: center;
			color: #ecf0f1;
			
			
		}
		.eod-end-date {
			font-size: 15px;
			margin-top: 10px;
			font-weight: 200;
			letter-spacing: 2px;
		}
		.eod-end-time {
			font-size: 15px;
			font-weight: bold;
			letter-spacing: 3px;
		}
		
		.flex-end-container {
		  display: flex;
		  justify-content: flex-end;
		}
		
		.fursan-main-container {
			display: flex;
			width: 100%;
			flex-direction: column;
		}

		.fursan-title {
			padding: 5px;
			font-size: 17px;
			font-weight: bold;
			border-bottom: 1px solid #ddd;
			text-align: center;
			color: #fff;
		}

		.fursan-content-container {
			display: flex;
			width: 100%;
			background-color: #f0f0f0; /* Added background color */
		}

		.fursan-left-container {
			width: 70%;
			padding-right: 10px;
		}

		.fursan-right-container {
			width: 30%;
			padding-left: 10px;
		}

		.fursan-container {
			height: 300px;
			overflow-y: auto;
			border: 1px solid #ddd;
			width: 100%;
		}

		.fursan-row {
			display: flex;
			border-bottom: 1px solid #ddd;
		}	

		.fursan-row:last-child {
			border-bottom: none;
		}

		.fursan-cell {
			padding: 10px;
			border-right: 1px solid #ddd;
			white-space: nowrap;
			overflow: hidden;
			text-overflow: ellipsis;
			font-size: 14px;
		}

		.fursan-cell:last-child {
			border-right: none;
		}

		.fursan-header {
			background: linear-gradient(to right, #87CEEB, #4682B4);
			border-bottom: 1px solid #ddd;
			position: sticky;
			top: 0;
			color: #fff;
		}

    .fursan-header .fursan-cell {
      font-weight: bold;
      text-align: center;
    }

    .fr-col-1 {
      flex: 0 0 13%;
    }

    .fr-col-2 {
      flex: 0 0 13%;
    }

    .fr-col-3 {
      flex: 1;
    }

    .fursan-row:hover {
      background-color: #f5f5f5;
    }
	
	/* donut chart styles */
    .fursan-bigWrapper {
       display: flex;
	  flex-direction: column;
	  align-items: center;
    }
    .fursan-donutTarget {
      display: inline-block;
      vertical-align: top;
    }
    .fursan-donut {
      height: 100%;
      width: 100%;
      position: relative;
      margin: 0 15% 15% 0;
    }
    .fursan-donut::before {
      content: "";
      display: block;
      position: absolute;
      z-index: 1;
      width: 50%;
      height: 50%;
      background: #3c3a3f;
      border-radius: 50%;
      top: 25%;
      left: 25%;
    }
    .fursan-donut::after {
      content: "";
      display: block;
      width: 50%;
      height: 1%;
      border-radius: 50%;
      box-shadow: 0 0 1.5% 2% rgba(0, 0, 0, 0.1);
      margin: 110% auto;
    }
    .fursan-donutWrapper {
       width: 160px;
	  height: 160px;
	  margin: 0 auto;
	  display: block;
	  position: relative;
	  overflow: hidden;
	  float: left;
    }
    .fursan-chunk {
      position: absolute;
      width: 100%;
      height: 100%;
      clip-path: polygon(50% 50%, 100% 0%, 0% 0%, 0% 100%);
    }
    .fursan-chunk span {
      display: block;
      position: absolute;
      top: 0;
      left: 0;
      width: 100%;
      height: 100%;
      border-radius: 50%;
      clip-path: polygon(50% 50%, 100% 0%, 0% 0%, 0% 100%);
    }
    .fursan-legendWrapper {
      display: block;
      margin: 20px;
      float: right;
	  
    }
    .legend {
      list-style-type: none;
	  padding: 0;
	  background: #616063;
	  padding: 10px;
	  font-size: 12px;
	  color: #ffffff;
	  box-shadow: 1px 1px 0 #2c2c2d, 2px 2px 0 #2c2c2d;
	  float: left;
    }
    .legend li {
      width: 150px;
      height: 1.25em;
      margin-bottom: 0.7em;
      padding-left: 0.5em;
      border-left: 1.25em solid black;
    }
    .legend em {
      font-style: normal;
    }
    .legend span {
      float: right;
    }
		</style>
		
		<script>
		
			let yPoints = [$eod_graph_values];

			function drawLineGraph(canvasId, dataPoints, lineColor, fillColor) {
			  let canvas = document.getElementById(canvasId);
			  let ctx = canvas.getContext('2d');
			  canvas.width = canvas.parentElement.offsetWidth;
			  canvas.height = canvas.parentElement.offsetHeight;

			  // Draw background grid
			  ctx.beginPath();
			  ctx.strokeStyle = '#ccc';
			  ctx.lineWidth = 0.5;
			  for (let i = 0; i < canvas.height; i += 20) {
				ctx.moveTo(0, i);
				ctx.lineTo(canvas.width, i);
			  }
			  for (let i = 0; i < canvas.width; i += 20) {
				ctx.moveTo(i, 0);
				ctx.lineTo(i, canvas.height);
			  }
			  ctx.stroke();

			  // Draw line graph
			  ctx.beginPath();
			  ctx.moveTo(0, canvas.height - (dataPoints[0] / 100) * canvas.height);
			  for (let i = 1; i < dataPoints.length; i++) {
				let x = (i / (dataPoints.length - 1)) * canvas.width;
				ctx.lineTo(x, canvas.height - (dataPoints[i] / 100) * canvas.height);
			  }
			  ctx.strokeStyle = lineColor;
			  ctx.lineWidth = 2;
			  ctx.stroke();

			  // Draw points
			  ctx.fillStyle = lineColor;
			  for (let i = 0; i < dataPoints.length; i++) {
				let x = (i / (dataPoints.length - 1)) * canvas.width;
				let y = canvas.height - (dataPoints[i] / 100) * canvas.height;
				ctx.beginPath();
				ctx.arc(x, y, 3, 0, 2 * Math.PI);
				ctx.fill();
			  }

			  // Fill area under line graph
			  ctx.beginPath();
			  ctx.moveTo(0, canvas.height);
			  ctx.lineTo(0, canvas.height - (dataPoints[0] / 100) * canvas.height);
			  for (let i = 1; i < dataPoints.length; i++) {
				let x = (i / (dataPoints.length - 1)) * canvas.width;
				ctx.lineTo(x, canvas.height - (dataPoints[i] / 100) * canvas.height);
			  }
			  ctx.lineTo(canvas.width, canvas.height);
			  ctx.closePath();
			  ctx.fillStyle = fillColor;
			  ctx.globalAlpha = 0.2;
			  ctx.fill();
			  ctx.globalAlpha = 1;
			}
			
			function initLogContainerSlider() {
			  let timeoutId;
			  let isHovering = false;
			  const logContainers = document.querySelectorAll('.alters-container');
			  let currentIndex = 0;

			  function showNextLogContainer() {
				if (isHovering) {
				  return;
				}
				logContainers.forEach((container) => {
				  container.classList.remove('active');
				  container.style.display = 'none';
				});
				logContainers[currentIndex].style.display = 'block';
				logContainers[currentIndex].style.position = 'relative';
				logContainers[currentIndex].classList.add('active');
				timeoutId = setTimeout(() => {
				  currentIndex = (currentIndex + 1) % logContainers.length;
				  showNextLogContainer();
				}, 4000); // wait for 4 seconds
			  }

			  logContainers.forEach((container) => {
				container.addEventListener('mouseover', () => {
				  isHovering = true;
				  clearTimeout(timeoutId);
				});
				container.addEventListener('mouseout', () => {
				  isHovering = false;
				  timeoutId = setTimeout(showNextLogContainer, 0); // trigger immediately
				});
			  });

			  if (logContainers.length > 0) {
				logContainers[0].style.display = 'block';
				logContainers[0].style.position = 'relative';
				logContainers[0].classList.add('active');
				timeoutId = setTimeout(showNextLogContainer, 4000); // start waiting after 4 seconds
			  }
			}

			function openPopup() {
				document.getElementById("popup").style.display = "block";
				document.getElementById("overlay").style.display = "block";
			  }

			  function closePopup() {
				document.getElementById("popup").style.display = "none";
				document.getElementById("overlay").style.display = "none";
			  }
			  
			  
			  function open_ops_Popup() {
				document.getElementById("popup").style.display = "block";
				document.getElementById("overlay").style.display = "block";
			  }

			  function close_ops_Popup() {
				document.getElementById("popup").style.display = "none";
				document.getElementById("overlay").style.display = "none";
			  }
			  
			  function opsOpenPopup() {
				document.getElementById("oops-popup").style.display = "block";
				document.getElementById("oops-overlay").style.display = "block";
			  }

			  function opsClosePopup() {
				document.getElementById("oops-popup").style.display = "none";
				document.getElementById("oops-overlay").style.display = "none";
			  }
			
			function focusOnfursanDiv() {
            const targetDiv = document.getElementById('myFocusfursanDiv');
            if (targetDiv) {
                targetDiv.focus();
            }
        }
		
		</script>
	</head>
	<body>
		<div class='row1'>
			<div class='col1' >
			<!-- Row 1 Title/EOD Graph start -->
				<div class='header-container'>
					<div class='current-process-container' style='display: flex; justify-content: space-between; align-items: center;'>
						<div class='ctx-pro-status-label-wrapper'>
							<span class='ctx-pro-status-loader-label-left'>END OF DAY</span>
							<span class='ctx-pro-status-label-bottom'>${ctx_sys_date}</span>
						</div>
						<div class='progress-container'>
						  <div class='g-pro-progress-style' style='display: flex; align-items: center;'>
							<div class='cur-pro-gauge-container' style="--needle-rotation: ${proc_cmp_degree}deg; --fill-percentage: 100%;">
							  <div class='cur-pro-gauge-center'></div>
							  <div class='cur-pro-gauge-needle'></div>
							</div>
							<span class='progress-text'>
							  <span class='detail'>${eod_process_status}</span><br>
							  <span class='detail'>${current_process_dtl}</span>
							</span>
						  </div>
						</div>
					</div>
					<div class='eod-alert-container'>
						${logs_alerts_body_str}
					</div>
					
					<div class='header-detail-container' style='width: 100%;'>
					  <div style='display: flex; justify-content: flex-end;'>
						${operation_tab_body}						
						<!-- Popup HTML -->
						${oper_html_body}

						<div class='shadow-box box-1'>
						  <div class='header'>EDW</div>
						  <div class='detail'>${edw_trn_time}</div>
						</div>
						<div class='shadow-box box-2'>
						  <div class='header'>GATEWAY</div>
						  <div class='detail'>${gw_trn_time}</div>
						</div>
						<div class='shadow-box box-3'>
						  <div class='header'>VCF</div>
						  <div class='detail'>${vcf_trn_time}</div>
						</div>
						<!-- Alfursan Alert -->
						${business_tab_body}	
					  </div>
					</div>
				</div>				
				<!-- Row 1 Title/EOD Graph End -->
				
				<!-- Row 2 Emboss/Donut/Bard/Area chart start-->
				<div class='split-column' style='flex-grow: 1;'>
					<div style='display: flex; width: 100%;'>
						<!-- Row 2 Column 1 (embossing detaila) start -->
						<div class='v-bar-section'>
							<div class='v-bar-container'>
								${emmboss_bar_html_str}
							</div>	
							<figcaption class='v-bar-caption'>Total No. of Cards Embossed on ${emb_cur_date}</figcaption>
						</div>
						<!-- Row 2 Column 1 (embossing detaila) end -->
						
						<!-- Row 2 Column 2 (settlement details) start -->
						<div class='settlement-section'>
							<div class='settle-chart-container'>
								<div class='settle-label settle-category-a settle-top-label'>VISA Card settlement [${visa_settlement_percent}%] [${total_visa_base2_txns}]</div>
								<div class='settle-donut-chart'>
									<div class='settle-center-text'>BASE2/IPM</div>
								</div>
								<div class='settle-bottom-labels'>
									<div class='settle-label settle-category-b'>Master settlement (${master_settlement_percent}%)[${total_master_ipm_txns}]</div>
								</div>
							</div>  
						</div>
						<!-- Row 2 Column 2 (settlement details) end -->
						
						<!-- Row 2 Column 3 (High time taken process) start -->
						<div class='h-bar-section'>
							<figcaption class='v-high-bar-caption'>Time Consumed Processes</figcaption>
							${h_time_pro_bars_html_str}
						</div>
						<!-- Row 2 Column 3 (High time taken process) end -->
						
						<!-- Row 2 Column 4 area chart start -->
						<div class='multi-analyser-container'>
							<div class="eod-start-datetime">
								EOD Graph.
							</div>
							<div class='graph-container'>
							   <div class='graph-wrapper'>
									<div class='eod-ctx-line-graph'>
										<canvas id='canvas' class='graph-canvas'></canvas>
									</div>
								</div>
							</div>
							<div class="eod-end-datetime">
								<div class="eod-end-date">${ctx_bus_date}</div>
								<div class="eod-end-time">${grh_eod_end_time}</div>
							</div>
						</div>
						<!-- Row 2 Column 4 area chart start -->
					</div>
				</div>
			</div>
		</div>
		<!-- Row 2 Emboss/Donut/Bard/Area chart end-->

		<!-- Row 3 gradient -->
		<div class='gradient-bar'></div>
		
		<!-- Row 4 Process and alerts start -->
		<div class='row3'>
			<div class='curved-container' style='display: flex;'>
				<!-- Row 4 column 1 Process detail start -->
				<div class='process-container-wrapper'>
					${process_detail_html_str}
				</div>
				
				<script>
					drawLineGraph('canvas', yPoints, '#fa0c5b', '#effa0c');
					initLogContainerSlider();
				</script>
			</div>
		</div>	
		<!-- Row 4 Process and alerts end -->
		<div class='gradient-bar'></div>
		<div class='row4'>
			${fursan_html_str}	
		</div>
      <script>
        function chunkSize(dataNum, dataTotal) {
          return (dataNum / dataTotal) * 360;
        }

        function addChunk(chunkSize, donutElement, offset, chunkID, color) {
          var chunk = document.createElement('div');
          chunk.className = 'fursan-chunk ' + chunkID;
          chunk.style.transform = 'rotate(' + offset + 'deg) translate3d(0,0,0)';
          var span = document.createElement('span');
          span.style.transform = 'rotate(' + (-179 + chunkSize) + 'deg) translate3d(0,0,0)';
          span.style.background = color;
          chunk.appendChild(span);
          donutElement.appendChild(chunk);
        }

        function iterateChunks(chunkSize, donutElement, offset, dataCount, chunkCount, color) {
          var chunkID = 's' + dataCount + '-' + chunkCount;
          var maxSize = 179;
          if (chunkSize <= maxSize) {
            addChunk(chunkSize, donutElement, offset, chunkID, color);
          } else {
            addChunk(maxSize, donutElement, offset, chunkID, color);
            iterateChunks(chunkSize - maxSize, donutElement, offset + maxSize, dataCount, chunkCount + 1, color);
          }
        }

        function createDonut(dataElement, donutElement) {
          var listData = [];
          var spans = dataElement.querySelectorAll('span');
          spans.forEach(function(span) {
            listData.push(Number(span.textContent));
          });
          var listTotal = listData.reduce((a, b) => a + b, 0);
          var offset = 0;
          var color = ["#FF5252", "#E040FB", "#7C4DFF", "#536DFE", "#40C4FF", "#18FFFF", "#64FFDA", "#69F0AE", "#B2FF59", "#EEFF41", "#FFFF00", "#FFD740", "#FFAB40", "#FF6E40"];
		  
listData.forEach(function(data, i) {
  var size = chunkSize(data, listTotal);
  iterateChunks(size, donutElement, offset, i, 0, color[i]);
  dataElement.querySelectorAll('li')[i].style.borderColor = color[i];
  offset += size;
});
}

var legend = document.querySelector('.fursan-donutTarget.legend');
var donut = document.querySelector('.fursan-donutTarget.fursan-donut');
createDonut(legend, donut);
</script>
		</div>
	</body>
</html>
EOF
)
	echo "preparing dasboard end"

}

function sftp_dasboard
{
#sftp the files to the common location for the view
cd $dashboard_dir
ctx_eod_db_file=$(ls -1 ctx_eod_dashbord*)
sftp $SFTP_USERNAME@$SFTP_HOST <<CTX_EOD_RPT
cd $sftp_app_support_dir
pwd
put -r $ctx_eod_db_file
bye
CTX_EOD_RPT
}

h_time_pro_bars_html_str=""
function add_high_time_process
{
	gr_row_count=0
	bg_gr_arry=(
	"background-image: linear-gradient(to right, #93c47d, #900000);" 
	"background-image: linear-gradient(to right, #80ffa2, #900000);" 
	"background-image: linear-gradient(to right, #8abbbb, #900000);" 
	"background-image: linear-gradient(to right, #ecca00, #900000);"
	"background-image: linear-gradient(to right, #ffefea, #900000);"
	"background-image: linear-gradient(to right, #80ffa2, #900000);"
	"background-image: linear-gradient(to right, #93c47d, #900000);" )	
	
	tot_milliseconds=$(get_in_milliseconds "$eod_start_time" "$eod_end_time")
	local group=("$@")
	h_time_pro_bars_html_str+="<div class='bar-main-container'>"
	for proc_detail_var in "${group[@]}"; do
		bg_gr_str="${bg_gr_arry[$gr_row_count]}"
		#echo "proc_detail_var --> $proc_detail_var"
		IFS='|' read -ra process_detail_array <<< "$proc_detail_var"
		d_process_name="${process_detail_array[0]}"
		#d_start_time=$(echo "${process_detail_array[1]}" | cut -d' ' -f2)
		#d_end_time=$(echo "${process_detail_array[2]}" | cut -d' ' -f2)
		#percent=$(calculate_percentage "${process_detail_array[4]}" "$tot_milliseconds")
		#d_status="${process_detail_array[3]}"
		#d_total_time="${process_detail_array[5]}"
		d_total_time=$(calculate_minutes "${process_detail_array[1]}" "${process_detail_array[2]}")
		#just to make bars visible
		percent="${process_detail_array[9]}"
		percent=$(( percent + 40 ))
		h_time_pro_bars_html_str+="<div class='h-bar-sub-container'>"
		h_time_pro_bars_html_str+="<div class='h-bar' style='color:#fff;width: ${percent}%;${bg_gr_str}'>${d_total_time}</div>"
		h_time_pro_bars_html_str+="<div class='h-bar-label'>${d_process_name}</div>"
		h_time_pro_bars_html_str+="</div>"
		((gr_row_count++))
	done
	h_time_pro_bars_html_str+="</div>"
}

total_no_process=0;total_completed_process=0;proc_cmp_degree=0;meta_refresh_str="";grh_eod_end_time=""
function start_dashboard_build
{
	#load all the process/sub process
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
					#exclude if the process in the exclude process list
					if [[ ! " ${excl_process_array[@]} " =~ " ${sub_fun_name} " ]]; then
						eod_process_array+=("$sub_log_file-${sub_fun_name}-$fatal_alert")
						total_no_process=$(( total_no_process + 1 ))
					fi
					
				done < <(sed -n "$(grep -n -m1  "$sub_start_pattern" "$script_name_sub" | cut -d: -f1),\
				$(grep -n -m1 $sub_end_pattern $script_name_sub | cut -d: -f1)p" ${script_name_sub} \
				| sed '/^[[:space:]]*#/d' | sed -n '/"/p' )
				continue
			fi
			###If the subfunction is having another pl script then get the sub process as well 
			#exclude if the process in the exclude process list
			if [[ ! " ${excl_process_array[@]} " =~ " ${fun_name} " ]]; then
				eod_process_array+=("$log_file-${fun_name}-$fatal_alert")
				total_no_process=$(( total_no_process + 1 ))
			fi
		done < <(sed -n "$(grep -n -m1  "$start_pattern" "$script_name" | cut -d: -f1),\
		$(grep -n -m1 $end_pattern $script_name | cut -d: -f1)p" ${script_name} \
		| sed '/^[[:space:]]*#/d' | sed -n '/"/p' )
	done
	
	#read the status file
	cd $eod_spool_dir
	spool_file_name=$(ls -1 CTX.EOD.STAT*)

	#get the embosing/settlment details
	emboss_settlement_details

	get_processes_details

	cp_array_length=${#completed_process_array[@]}
	exl_pro_length=${#excl_process_array[@]}
	
	r_completed_process_array=()
	# Loop from the last element to the first
	for (( i=$((cp_array_length-1)); i>=0; i-- )); do
		r_completed_process_array+=("${completed_process_array[$i]}")
	done
	
	for ((i = 0; i < ${#r_completed_process_array[@]}; i += 5)); do
		group_sub_array=("${r_completed_process_array[@]:i:5}")
		add_process_details_row "${group_sub_array[@]}"
	done
	
	IFS=$'\n' sorted_process_arry=($(sort -t '|' -k 5 -n -r <<<"${completed_process_array[*]}")) 
	h_group_sub_array=("${sorted_process_arry[@]:0:6}")
	add_high_time_process "${h_group_sub_array[@]}"
	
	get_eod_graph_details

	#get_ctx_alerts_details
	
	get_top_detail
	
	prepare_operation_detail
	
	#get_eod_logs_details
	#total_completed_process=$(( total_completed_process + exl_pro_length))
	
	#proc_cmp_degree=$(printf "%.0f" $(echo "scale=2; $total_completed_process * 1.7045" | bc -l))
	
	proc_cmp_degree=$(( ((total_completed_process * 100) / total_no_process) - 10 ))
	
	if [ "$eod_process_status" != "EOD Completed" ]; then
		meta_refresh_str="<meta http-equiv='refresh' content='60'>"
	fi
	
	get_alfursan_detail
	
	grh_eod_end_time=$(echo "$eod_end_time" | awk '{print $2}')
	prepare_eod_dashboard
}


TO_EMAIL="Cortex_Support@anb.com.sa"
#TO_EMAIL="nrosemary@anb.com.sa"
FROM_EMAIL="Cortex_Support@anb.com.sa"
SUBJECT="End of Day Process Notification"
function notify_eod_completion
{
	cd ${eod_spool_dir}
	attachment_name="Cortex EOD Dashbaord.html"
	attachment_file=$(ls -1 ${dashbaord_file}*_done.html)
	mail_html_body="<html>"
	mail_html_body+="<body style='font-family: Calibri, Arial, sans-serif; font-size: 12pt;'>"
	mail_html_body+="<p>Dear Team,</p>"
	mail_html_body+="<h4 style='color: #2F4F7F;'>This is an automated e-mail to notify that Cortex EOD completed</h4>"
	mail_html_body+="<p>Please find the attached dashboard for your review</p>"
	mail_html_body+="<p>Dashboard also available in <a href='#' onclick='window.open('\\fsho\CortexAppFiles\app_support', '_blank');'>\\fsho\CortexAppFiles\app_support</a></p>"
	mail_html_body+="<p>Best regards,</p>"
	mail_html_body+="<p>Cortex Support</p>"
	mail_html_body+="</body>"
	mail_html_body+="</html>"


	(
		echo "To: $TO_EMAIL"
		echo "From: $FROM_EMAIL"
		echo "Subject: $SUBJECT"
		echo "MIME-Version: 1.0"
		echo "Content-Type: multipart/mixed; boundary=boundary"

		echo "--boundary"
		echo "Content-Type: text/html; charset=UTF-8"
		echo ""
		echo "$mail_html_body"

		echo "--boundary"
		echo "Content-Type: application/octet-stream"
		echo "Content-Disposition: attachment; filename=\"$attachment_name\""
		echo "Content-Transfer-Encoding: base64"
		echo ""
		base64 "$attachment_file"
		echo
		
	) | sendmail -t

}

#eod eod_mon_file for the dashbaord
epd_mon_spool_dir="/ctxdata/anb/app_monitoring/spool"

function get_sftp_eod_mon_file {
  cd /ctxdata/anb/app_monitoring/spool
  rm -r ${eod_mon_stat_file}*
  
  echo "getting the latest exceptions file from fsho "
  latest_file=$(sftp $SFTP_USERNAME@$SFTP_HOST <<EOF
cd $sftp_app_support_dir
ls -t ${eod_mon_stat_file}*
EOF
)

latest_file=$(echo "$latest_file" | tail -n 1)
sftp $SFTP_USERNAME@$SFTP_HOST <<EOF
cd $sftp_app_support_dir
get $latest_file
bye
EOF
}

function main
{	
	get_sftp_eod_mon_file
	
	d_finished_file_pattern="${dashbaord_file}*_done.html"
	s_finished_file_pattern="CTX.EOD.STAT_*.finished"
	if ls ${eod_spool_dir}/${d_finished_file_pattern} > /dev/null 2>&1
	then
		echo "EOD already completed exiting"
		exit;
	else 
		start_dashboard_build
		echo "Sftp the dashboard file to fsho"
		sftp_dasboard
		
		eod_stat_file="${eod_spool_dir}/${s_finished_file_pattern}"
		if ls $eod_stat_file > /dev/null 2>&1
		then
			d_unfin_file=$(ls -1 ${dashboard_dir}${dashbaord_file}*)
			mv ${d_unfin_file} ${dashboard_dir}${dashbaord_file}_${current_date}_done.html
			
			cur_date_eod_done_file=${ctx_sys_date}_${dashbaord_file}".html"
			cp ${dashboard_dir}${dashbaord_file}_${current_date}_done.html $cur_date_eod_done_file
			sftp $SFTP_USERNAME@$SFTP_HOST <<CTX_EOD_RPT
cd $sftp_app_support_dir
pwd
put -r $cur_date_eod_done_file
bye
CTX_EOD_RPT
			rm $cur_date_eod_done_file
			notify_eod_completion
		fi
	fi
}

main

