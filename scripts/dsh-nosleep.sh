#!/bin/sh
# 让 disablesleep 开机自动生效。
#
# 为什么需要重试：disablesleep 不跨重启保留，而且开机早期 powerd 会把它覆盖回 0，
# 所以脚本设置后要校验结果，失败就重试；10 次全部失败才记录日志。
#
# 安装：见仓库 README §八

for i in 1 2 3 4 5 6 7 8 9 10; do
    /usr/bin/pmset -a disablesleep 1 2>/dev/null
    [ "$(/usr/bin/pmset -g | /usr/bin/awk '/SleepDisabled/{print $2}')" = "1" ] && exit 0
    sleep 3
done

echo "$(date '+%F %T') dsh-nosleep FAILED after 10 tries" >> /var/log/dsh-nosleep.log
exit 1
