#!/bin/bash
#title          :set_env_config.sh
#description    :Script set the log files and alerts
#author		 	:nizil
#version        :0.1    
#usage		 	:bash set_env_config.sh
#notes          :Install Vim or putty to use this script.
#bash_version   :4.4.20(1)-release/${BASH_VERSION}  

. /cortex/anb/conf/setanb 
. /cortex/anb/scripts/monitoring_scripts/setdb_env.sh

#IDEMIA_PUBLIC_KEY="0C4A2ABAFC22C86CAAFFA00E3186D0BE953DFF01"
IDEMIA_PUBLIC_KEY="4F7C545212C23E018AE43AA9263D987F28E842E6"
cipher_pwd="bnA@4312"

log_date_format=`date +'%Y%m%d'`
current_date=`date "+%Y%m%d"`
yesterday_date=`date -d "yesterday" "+%Y%m%d"`
bak_date_time=$(date '+_%Y%m%d_%H%M%S');
current_log_date=`date +'%Y%m%d'`

#YYMMDD
yesterday_date_s=`date -d "yesterday" "+%y%m%d"`
#YYMMDD
current_date_s=`date "+%y%m%d"`
#Host name with domain
HOST_NAME=`hostname`

anb_srl_ctxa1="anb-srl-ctxa1"
anb_drl_ctxa1="anb-drl-ctxa1"
anb_srl_ctxa2="anb-srl-ctxa2"
anb_drl_ctxa2="anb-drl-ctxa2"
anb_srl_ctxw1="anb-srl-ctxw1"
anb_drl_ctxw1="anb-drl-ctxw1"
anb_srl_ctxw2="anb-srl-ctxw2"
anb_drl_ctxw2="anb-drl-ctxw2"

#hostnames for both nodes transaction report
hn=$(hostname -f)
host_name=${hn//".anb.net"/}
host_name_1=$(echo "$host_name" | sed 's/ctxa2/ctxa1/g')


#BASE DIRS
APP_MON_BASEDIR="/ctxdata/anb/app_monitoring"

#ALERT FILES
TRANSACTION_ALERT_FILE="$APP_MON_BASEDIR/alerts/CTX.TXN.Error"
CARD_OPS_ALERT="$APP_MON_BASEDIR/alerts/CTX.OPS.Error"
FILE_MISSING_ALERT="$APP_MON_BASEDIR/alerts/CTX.FILE.Error"
ERROR_LOGS_ALERT="$APP_MON_BASEDIR/alerts/CTX.LOGS.Error"
VISA_ADVICE_ALERT="$APP_MON_BASEDIR/alerts/CTX.VISA.Error"
MASTER_ADVICE_ALERT="$APP_MON_BASEDIR/alerts/CTX.MASTER.Error"
OVER_LIMIT_ALERT="$APP_MON_BASEDIR/alerts/over_limit_card.txt"
CTX_PROCESS_ALERT="$APP_MON_BASEDIR/alerts/CTX.PROCESS.Error"
EOD_ALERT_FILE="$APP_MON_BASEDIR/alerts/CTX.EOD.Error"

#Future logs
MCC_OD_ALERT="$APP_MON_BASEDIR/alerts/CTX.MCC.OD.Error"
#Future logs

encrypt_db_pass(){
	echo "$1" | openssl enc -aes-256-cbc -a -pass pass:"$cipher_pwd"
}

decrypt_db_pass(){
	echo "$1" | openssl enc -d -aes-256-cbc -a -pass pass:"$cipher_pwd"
}

#LOG FIlES
MON_DEBUG_LOG="$APP_MON_BASEDIR/logs/ctx_monitoring_log.$current_log_date"
CTX_DAILY_LOG_DIR="/cortex/anb/tmp"

#TRANSACTION HISTORY CTXNH
txn_history_file="$APP_MON_BASEDIR/txn_history/txn_history.$host_name"."$current_date"
node1_txn_history_file="txn_history.$host_name_1"."$current_date"

#CTXNH log file, reading this file time to time check the transaction data
ctxnh_file="/cortex/anb/tmp/CTXNH"
#ctxnh_file="/tmp/nizil/CTXNH"

#CTXNH run file based on the below file count only entire script is running
ctxnhrun_file="$APP_MON_BASEDIR/config/.$current_date.ctxnhrun"
yesterday_ctxnhrun_file="$APP_MON_BASEDIR/config/.$yesterday_date.ctxnhrun"

#this is toc check CTXNH log files moved to arcdbg direcory
ctxnh_arcdbg_file="/cortex/anb/arcdbg/`date +%m%d`/0000/CTXNH.gz"

visa_advice_alert="$APP_MON_BASEDIR/alerts/CTXNH_VISA_MON_ALERT"
master_advice_alert="$APP_MON_BASEDIR/alerts/CTXNH_MASTER_MON_ALERT"
transaction_alert_file="$APP_MON_BASEDIR/alerts/CTX.TXN.Error"

#Database/File out
SVC_DB_OUT="$APP_MON_BASEDIR/data/svc_db.out"
EXCEPTION_OUT="$APP_MON_BASEDIR/data/exceptions.out"
OVERLIMIT_DB_OUT="$APP_MON_BASEDIR/data/over_limit_db.out"

#exception
execption_sftp_dir="/cortexfiles/app_support"
exception_dir="$APP_MON_BASEDIR/data/"
exception_file_prefix="exception_"
EXCEPTION_LOG_FILE="$APP_MON_BASEDIR/data/exception_trace.out"

#settlement files direcory
BASE2_SFTP_DIR=/cortexfiles/cortex_settlement/visa/base2
IPM_SFTP_DIR=/cortexfiles/cortex_settlement/mastercard/ipm/
BASE2_FILE_NAME=SAVE.INCOMING*EPIN.TXT
IPM_FILE_NAME=TT112T0

#VCF
VCF_FILE_DIR=/cortex/anb/out/vcf/
VCF_ARCHIVE_FILE_DIR=/cortex/anb/out/vcf/archive/
VCF_ENCRYPTED_FILE_EXTEN=".enc"
VCF_ZIPPED_FILE_EXTEN=".tar.gz"
VCF_FILE_NAME="vcffilename_"$yesterday_date
VCF_ALERT_MSG=""
VCF_SEVERITY=""

SFTP_GW111_DIR=/cortexfiles/cortex_settlement/gw111/
SFTP_MR16_DIR=/cortexfiles/cortex_settlement/reports/
GW17_FILE=GW1
R16_FILE=R16

#EDW Files 
edw_file_current_date=$(date '+%d%m%y')*
edw_file_yesterday_date=$(date -d "1 day ago" '+%d%m%y')*
edw_ctxi_out_dir=/ctx-i/out/
#EDW DAILY FILES
EDW_DAILY_FILES=(
"PRD.GPZD023.G2ED.ANB259." "PRD.GPZD023.G2ED.ANB258." "PRD.GPZD022.G2PT.ANB259." "PRD.GPZD022.G2PT.ANB258." 
"PRD.GPZD021.G2PA.ANB259." "PRD.GPZD021.G2PA.ANB258." "PRD.DU621C.ATSEUP.ANB258." "PRD.DU621B.ATSEUP.ANB258." 
"PRD.DU621A.ATSEUP.ANB259." "PRD.DU621A.ATSEUP.ANB258." "PRD.DC124A.L2BSUP.ANB259." "PRD.DC124A.L2BSUP.ANB258."  
"PRD.DC123A.L2EDUP.ANB259." "PRD.DC123A.L2EDUP.ANB258." "PRD.DC122A.L25LUP.ANB259." "PRD.DC122A.L25LUP.ANB258." 
"PRD.AZD001P.L2PT.ANB259." "PRD.AZD001P.L2PT.ANB258." "PRD.AZD001P.L2NA.ANB259." "PRD.AZD001P.L2NA.ANB258." "PRD.AZD001P.L2LM.ANB259." 
"PRD.AZD001P.L2LM.ANB258." "PRD.AZD001P.L2LB.ANB259." "PRD.AZD001P.L2LB.ANB258." "PRD.AZD001P.L2GT.ANB259." "PRD.AZD001P.L2GT.ANB258." 
"PRD.AZD001P.L2BX.ANB259." "PRD.AZD001P.L2BX.ANB258." "PRD.AZD001P.L2BC.ANB258." "PRD.AZD001P.FTDWZA.ANB259." "PRD.AZD001P.FTDWZA.ANB258." 
"PRD.AZD001P.ATO2UP.ANB259." "PRD.AZD001P.ATO2UP.ANB258." "PRD.AZD001P.ATO1UP.ANB259." "PRD.AZD001P.ATO1UP.ANB258." "PRD.ARDLY4M.ATCH.ANB259." "PRD.ARDLY4M.ATCH.ANB258."
)

#monitoring_logs
monitoringLogsDir="$APP_MON_BASEDIR/monitoring_logs/monitoring_logs"
process_alert="$APP_MON_BASEDIR/alerts/process_alert.txt"
process_alert_bk="$APP_MON_BASEDIR/alerts/bk_process_alert.txt"
critical_alert="$APP_MON_BASEDIR/alerts/critical_alert.txt"
appAvaliabilityAlert="$APP_MON_BASEDIR/alerts/app_avaliability_alert.txt"

#MCPC
mcc_excl_acc_array=(6824000000005151)

ALERT_FATAL="FATAL"
ALERT_WARNING="WARNING"
ALERT_CRITICAL="CRITICAL"

MON_LOGS_ARCH_DIR="/ctxdata/anb/app_monitoring/archives/"
A_SPOOL_DIR="spool"
A_LOGS_DIR="logs"
A_MONITORING_LOGS_DIR="monitoring_logs"
A_ALERTS_DIR="alerts"

CRITICAL_LABEL="CRITICAL"
FATAL_LABEL="FATAL"
WARNING_LABEL="WARNING"

atte_sftp_dir="/ctx-i/out/"

dec_ctx_db_pwd=$(decrypt_db_pass $ENC_ORACLE_PASSWORD)
dec_apx_db_pwd=$(decrypt_db_pass $ENC_APEX_PASSWORD)
PIPE_delimiter="|"

move_file() {
	if [ -f "$1" ]; then
		mv "$1" "$2"
	else
		echo "Error: File '$1' not found."
	fi
}


function alert() 
{
	local severity=$1 content=$2 alert_file=$3
	echo "$severity | $content" >> "$alert_file"
}

alert_critical() { alert CRITICAL "$1" "$2"; }
alert_minor() { alert MINOR "$1" "$2"; }
alert_major() { alert MAJOR "$1" "$2"; }
alert_normal() { alert NORMAL "$1" "$2"; }


#####VAU
VAU_TARGET_DIR="/ctxdata/anb/out/VAU"
VAU_RECIPIENT="85A0783A0E8E83CF"
VAU_SIGNING_KEY="437308542432625A"
VAU_OUTPUT_DIR="${VAU_TARGET_DIR}/encrypted"
VAU_PROCESSED_FILE_PATH="${VAU_TARGET_DIR}/processed"
VAU_SIGNING_PASSPHRASE="Asd123*456#"