#!/bin/bash

red='\033[0;31m'
green='\033[0;32m'
yellow='\033[0;33m'
plain='\033[0m'

# check root
[[ $EUID -ne 0 ]] && echo -e "${red}错误: ${plain} 必须使用root用户运行此脚本！\n" && exit 1

# check os
if [[ -f /etc/redhat-release ]]; then
    release="centos"
elif cat /etc/issue | grep -Eqi "alpine"; then
    release="alpine"
elif cat /etc/issue | grep -Eqi "debian"; then
    release="debian"
elif cat /etc/issue | grep -Eqi "ubuntu"; then
    release="ubuntu"
elif cat /etc/issue | grep -Eqi "centos|red hat|redhat|rocky|alma|oracle linux"; then
    release="centos"
elif cat /proc/version | grep -Eqi "debian"; then
    release="debian"
elif cat /proc/version | grep -Eqi "ubuntu"; then
    release="ubuntu"
elif cat /proc/version | grep -Eqi "centos|red hat|redhat|rocky|alma|oracle linux"; then
    release="centos"
elif cat /proc/version | grep -Eqi "arch"; then
    release="arch"
else
    echo -e "${red}未检测到系统版本，请联系脚本作者！${plain}\n" && exit 1
fi

# os version
if [[ -f /etc/os-release ]]; then
    os_version=$(awk -F'[= ."]' '/VERSION_ID/{print $3}' /etc/os-release)
fi
if [[ -z "$os_version" && -f /etc/lsb-release ]]; then
    os_version=$(awk -F'[= ."]+' '/DISTRIB_RELEASE/{print $2}' /etc/lsb-release)
fi

if [[ x"${release}" == x"centos" ]]; then
    if [[ ${os_version} -le 6 ]]; then
        echo -e "${red}请使用 CentOS 7 或更高版本的系统！${plain}\n" && exit 1
    fi
    if [[ ${os_version} -eq 7 ]]; then
        echo -e "${red}注意： CentOS 7 无法使用hysteria1/2协议！${plain}\n"
    fi
elif [[ x"${release}" == x"ubuntu" ]]; then
    if [[ ${os_version} -lt 16 ]]; then
        echo -e "${red}请使用 Ubuntu 16 或更高版本的系统！${plain}\n" && exit 1
    fi
elif [[ x"${release}" == x"debian" ]]; then
    if [[ ${os_version} -lt 8 ]]; then
        echo -e "${red}请使用 Debian 8 或更高版本的系统！${plain}\n" && exit 1
    fi
fi

# 检查系统是否有 IPv6 地址
check_ipv6_support() {
    if ip -6 addr | grep -q "inet6"; then
        echo "1"  # 支持 IPv6
    else
        echo "0"  # 不支持 IPv6
    fi
}

confirm() {
    if [[ $# > 1 ]]; then
        echo && read -rp "$1 [默认$2]: " temp
        if [[ x"${temp}" == x"" ]]; then
            temp=$2
        fi
    else
        read -rp "$1 [y/n]: " temp
    fi
    if [[ x"${temp}" == x"y" || x"${temp}" == x"Y" ]]; then
        return 0
    else
        return 1
    fi
}

confirm_restart() {
    confirm "是否重启V2bX" "y"
    if [[ $? == 0 ]]; then
        restart
    else
        show_menu
    fi
}

before_show_menu() {
    echo && echo -n -e "${yellow}按回车返回主菜单: ${plain}" && read temp
    show_menu
}

install() {
    bash <(curl -Ls https://raw.githubusercontent.com/w243420707/v2bx_rev/main/scripts/install.sh)
    if [[ $? == 0 ]]; then
        if [[ $# == 0 ]]; then
            start
        else
            start 0
        fi
    fi
}

update() {
    if [[ $# == 0 ]]; then
        echo && echo -n -e "输入指定版本(默认最新版): " && read version
    else
        version=$2
    fi
    bash <(curl -Ls https://raw.githubusercontent.com/w243420707/v2bx_rev/main/scripts/install.sh) $version
    if [[ $? == 0 ]]; then
        echo -e "${green}更新完成，已自动重启 V2bX，请使用 V2bX log 查看运行日志${plain}"
        exit
    fi

    if [[ $# == 0 ]]; then
        before_show_menu
    fi
}

config() {
    echo "V2bX在修改配置后会自动尝试重启"
    vi /etc/V2bX/config.json
    sleep 2
    restart
    check_status
    case $? in
        0)
            echo -e "V2bX状态: ${green}已运行${plain}"
            ;;
        1)
            echo -e "检测到您未启动V2bX或V2bX自动重启失败，是否查看日志？[Y/n]" && echo
            read -e -rp "(默认: y):" yn
            [[ -z ${yn} ]] && yn="y"
            if [[ ${yn} == [Yy] ]]; then
               show_log
            fi
            ;;
        2)
            echo -e "V2bX状态: ${red}未安装${plain}"
    esac
}

uninstall() {
    confirm "确定要卸载 V2bX 吗?" "n"
    if [[ $? != 0 ]]; then
        if [[ $# == 0 ]]; then
            show_menu
        fi
        return 0
    fi
    if [[ x"${release}" == x"alpine" ]]; then
        service V2bX stop
        rc-update del V2bX
        rm /etc/init.d/V2bX -f
    else
        systemctl stop V2bX
        systemctl disable V2bX
        rm /etc/systemd/system/V2bX.service -f
        systemctl daemon-reload
        systemctl reset-failed
    fi
    chain_cron_remove
    chain_unlock
    rm /etc/V2bX/ -rf
    rm /usr/local/V2bX/ -rf

    echo ""
    echo -e "卸载成功，如果你想删除此脚本，则退出脚本后运行 ${green}rm /usr/bin/V2bX -f${plain} 进行删除"
    echo ""

    if [[ $# == 0 ]]; then
        before_show_menu
    fi
}

start() {
    check_status
    if [[ $? == 0 ]]; then
        echo ""
        echo -e "${green}V2bX已运行，无需再次启动，如需重启请选择重启${plain}"
    else
        if [[ x"${release}" == x"alpine" ]]; then
            service V2bX start
        else
            systemctl start V2bX
        fi
        sleep 2
        check_status
        if [[ $? == 0 ]]; then
            echo -e "${green}V2bX 启动成功，请使用 V2bX log 查看运行日志${plain}"
        else
            echo -e "${red}V2bX可能启动失败，请稍后使用 V2bX log 查看日志信息${plain}"
        fi
    fi

    if [[ $# == 0 ]]; then
        before_show_menu
    fi
}

stop() {
    if [[ x"${release}" == x"alpine" ]]; then
        service V2bX stop
    else
        systemctl stop V2bX
    fi
    sleep 2
    check_status
    if [[ $? == 1 ]]; then
        echo -e "${green}V2bX 停止成功${plain}"
    else
        echo -e "${red}V2bX停止失败，可能是因为停止时间超过了两秒，请稍后查看日志信息${plain}"
    fi

    if [[ $# == 0 ]]; then
        before_show_menu
    fi
}

restart() {
    if [[ x"${release}" == x"alpine" ]]; then
        service V2bX restart
    else
        systemctl restart V2bX
    fi
    sleep 2
    check_status
    if [[ $? == 0 ]]; then
        echo -e "${green}V2bX 重启成功，请使用 V2bX log 查看运行日志${plain}"
    else
        echo -e "${red}V2bX可能启动失败，请稍后使用 V2bX log 查看日志信息${plain}"
    fi
    if [[ $# == 0 ]]; then
        before_show_menu
    fi
}

status() {
    if [[ x"${release}" == x"alpine" ]]; then
        service V2bX status
    else
        systemctl status V2bX --no-pager -l
    fi
    if [[ $# == 0 ]]; then
        before_show_menu
    fi
}

enable() {
    if [[ x"${release}" == x"alpine" ]]; then
        rc-update add V2bX
    else
        systemctl enable V2bX
    fi
    if [[ $? == 0 ]]; then
        echo -e "${green}V2bX 设置开机自启成功${plain}"
    else
        echo -e "${red}V2bX 设置开机自启失败${plain}"
    fi

    if [[ $# == 0 ]]; then
        before_show_menu
    fi
}

disable() {
    if [[ x"${release}" == x"alpine" ]]; then
        rc-update del V2bX
    else
        systemctl disable V2bX
    fi
    if [[ $? == 0 ]]; then
        echo -e "${green}V2bX 取消开机自启成功${plain}"
    else
        echo -e "${red}V2bX 取消开机自启失败${plain}"
    fi

    if [[ $# == 0 ]]; then
        before_show_menu
    fi
}

show_log() {
    if [[ x"${release}" == x"alpine" ]]; then
        echo -e "${red}alpine系统暂不支持日志查看${plain}\n" && exit 1
    else
        journalctl -u V2bX.service -e --no-pager -f
    fi
    if [[ $# == 0 ]]; then
        before_show_menu
    fi
}

install_bbr() {
    bash <(curl -L -s https://github.com/ylx2016/Linux-NetSpeed/raw/master/tcpx.sh)
}

update_shell() {
    wget -O /usr/bin/V2bX -N --no-check-certificate https://raw.githubusercontent.com/w243420707/v2bx_rev/main/scripts/V2bX.sh
    if [[ $? != 0 ]]; then
        echo ""
        echo -e "${red}下载脚本失败，请检查本机能否连接 Github${plain}"
        before_show_menu
    else
        chmod +x /usr/bin/V2bX
        echo -e "${green}升级脚本成功，请重新运行脚本${plain}" && exit 0
    fi
}

# 0: running, 1: not running, 2: not installed
check_status() {
    if [[ ! -f /usr/local/V2bX/V2bX ]]; then
        return 2
    fi
    if [[ x"${release}" == x"alpine" ]]; then
        temp=$(service V2bX status | awk '{print $3}')
        if [[ x"${temp}" == x"started" ]]; then
            return 0
        else
            return 1
        fi
    else
        temp=$(systemctl status V2bX | grep Active | awk '{print $3}' | cut -d "(" -f2 | cut -d ")" -f1)
        if [[ x"${temp}" == x"running" ]]; then
            return 0
        else
            return 1
        fi
    fi
}

check_enabled() {
    if [[ x"${release}" == x"alpine" ]]; then
        temp=$(rc-update show | grep V2bX)
        if [[ x"${temp}" == x"" ]]; then
            return 1
        else
            return 0
        fi
    else
        temp=$(systemctl is-enabled V2bX)
        if [[ x"${temp}" == x"enabled" ]]; then
            return 0
        else
            return 1;
        fi
    fi
}

check_uninstall() {
    check_status
    if [[ $? != 2 ]]; then
        echo ""
        echo -e "${red}V2bX已安装，请不要重复安装${plain}"
        if [[ $# == 0 ]]; then
            before_show_menu
        fi
        return 1
    else
        return 0
    fi
}

check_install() {
    check_status
    if [[ $? == 2 ]]; then
        echo ""
        echo -e "${red}请先安装V2bX${plain}"
        if [[ $# == 0 ]]; then
            before_show_menu
        fi
        return 1
    else
        return 0
    fi
}

show_status() {
    check_status
    case $? in
        0)
            echo -e "V2bX状态: ${green}已运行${plain}"
            show_enable_status
            ;;
        1)
            echo -e "V2bX状态: ${yellow}未运行${plain}"
            show_enable_status
            ;;
        2)
            echo -e "V2bX状态: ${red}未安装${plain}"
    esac
}

show_enable_status() {
    check_enabled
    if [[ $? == 0 ]]; then
        echo -e "是否开机自启: ${green}是${plain}"
    else
        echo -e "是否开机自启: ${red}否${plain}"
    fi
}

generate_x25519_key() {
    echo -n "正在生成 x25519 密钥："
    /usr/local/V2bX/V2bX x25519
    echo ""
    if [[ $# == 0 ]]; then
        before_show_menu
    fi
}

show_V2bX_version() {
    echo -n "V2bX 版本："
    /usr/local/V2bX/V2bX version
    echo ""
    if [[ $# == 0 ]]; then
        before_show_menu
    fi
}

add_node_config() {
    echo -e "${green}请选择节点核心类型：${plain}"
    echo -e "${green}1. xray${plain}"
    echo -e "${green}2. singbox${plain}"
    echo -e "${green}3. hysteria2${plain}"
    read -rp "请输入：" core_type
    if [ "$core_type" == "1" ]; then
        core="xray"
        core_xray=true
    elif [ "$core_type" == "2" ]; then
        core="sing"
        core_sing=true
    elif [ "$core_type" == "3" ]; then
        core="hysteria2"
        core_hysteria2=true
    else
        echo "无效的选择。请选择 1 2 3。"
        continue
    fi
    while true; do
        read -rp "请输入节点Node ID：" NodeID
        # 判断NodeID是否为正整数
        if [[ "$NodeID" =~ ^[0-9]+$ ]]; then
            break  # 输入正确，退出循环
        else
            echo "错误：请输入正确的数字作为Node ID。"
        fi
    done

    if [ "$core_hysteria2" = true ] && [ "$core_xray" = false ] && [ "$core_sing" = false ]; then
        NodeType="hysteria2"
    else
        echo -e "${yellow}请选择节点传输协议：${plain}"
        echo -e "${green}1. Shadowsocks${plain}"
        echo -e "${green}2. Vless${plain}"
        echo -e "${green}3. Vmess${plain}"
        if [ "$core_sing" == true ]; then
            echo -e "${green}4. Hysteria${plain}"
            echo -e "${green}5. Hysteria2${plain}"
        fi
        if [ "$core_hysteria2" == true ] && [ "$core_sing" = false ]; then
            echo -e "${green}5. Hysteria2${plain}"
        fi
        echo -e "${green}6. Trojan${plain}"  
        if [ "$core_sing" == true ]; then
            echo -e "${green}7. Tuic${plain}"
            echo -e "${green}8. AnyTLS${plain}"
        fi
        read -rp "请输入：" NodeType
        case "$NodeType" in
            1 ) NodeType="shadowsocks" ;;
            2 ) NodeType="vless" ;;
            3 ) NodeType="vmess" ;;
            4 ) NodeType="hysteria" ;;
            5 ) NodeType="hysteria2" ;;
            6 ) NodeType="trojan" ;;
            7 ) NodeType="tuic" ;;
            8 ) NodeType="anytls" ;;
            * ) NodeType="shadowsocks" ;;
        esac
    fi
    fastopen=true
    if [ "$NodeType" == "vless" ]; then
        read -rp "请选择是否为reality节点？(y/n)" isreality
    elif [ "$NodeType" == "hysteria" ] || [ "$NodeType" == "hysteria2" ] || [ "$NodeType" == "tuic" ] || [ "$NodeType" == "anytls" ]; then
        fastopen=false
        istls="y"
    fi

    if [[ "$isreality" != "y" && "$isreality" != "Y" &&  "$istls" != "y" ]]; then
        read -rp "请选择是否进行TLS配置？(y/n)" istls
    fi

    certmode="none"
    certdomain="example.com"
    if [[ "$isreality" != "y" && "$isreality" != "Y" && ( "$istls" == "y" || "$istls" == "Y" ) ]]; then
        echo -e "${yellow}请选择证书申请模式：${plain}"
        echo -e "${green}1. http模式自动申请，节点域名已正确解析${plain}"
        echo -e "${green}2. dns模式自动申请，需填入正确域名服务商API参数${plain}"
        echo -e "${green}3. self模式，自签证书或提供已有证书文件${plain}"
        read -rp "请输入：" certmode
        case "$certmode" in
            1 ) certmode="http" ;;
            2 ) certmode="dns" ;;
            3 ) certmode="self" ;;
        esac
        read -rp "请输入节点证书域名(example.com)：" certdomain
        if [ "$certmode" != "http" ]; then
            echo -e "${red}请手动修改配置文件后重启V2bX！${plain}"
        fi
    fi
    ipv6_support=$(check_ipv6_support)
    listen_ip="0.0.0.0"
    if [ "$ipv6_support" -eq 1 ]; then
        listen_ip="::"
    fi
    node_config=""
    if [ "$core_type" == "1" ]; then 
    node_config=$(cat <<EOF
{
            "Core": "$core",
            "ApiHost": "$ApiHost",
            "ApiKey": "$ApiKey",
            "NodeID": $NodeID,
            "NodeType": "$NodeType",
            "Timeout": 30,
            "ListenIP": "0.0.0.0",
            "SendIP": "0.0.0.0",
            "DeviceOnlineMinTraffic": 200,
            "MinReportTraffic": 0,
            "EnableProxyProtocol": false,
            "EnableUot": true,
            "EnableTFO": true,
            "DNSType": "UseIPv4",
            "CertConfig": {
                "CertMode": "$certmode",
                "RejectUnknownSni": false,
                "CertDomain": "$certdomain",
                "CertFile": "/etc/V2bX/fullchain.cer",
                "KeyFile": "/etc/V2bX/cert.key",
                "Email": "v2bx@github.com",
                "Provider": "cloudflare",
                "DNSEnv": {
                    "EnvName": "env1"
                }
            }
        },
EOF
)
    elif [ "$core_type" == "2" ]; then
    node_config=$(cat <<EOF
{
            "Core": "$core",
            "ApiHost": "$ApiHost",
            "ApiKey": "$ApiKey",
            "NodeID": $NodeID,
            "NodeType": "$NodeType",
            "Timeout": 30,
            "ListenIP": "$listen_ip",
            "SendIP": "0.0.0.0",
            "DeviceOnlineMinTraffic": 200,
            "MinReportTraffic": 0,
            "TCPFastOpen": $fastopen,
            "SniffEnabled": true,
            "CertConfig": {
                "CertMode": "$certmode",
                "RejectUnknownSni": false,
                "CertDomain": "$certdomain",
                "CertFile": "/etc/V2bX/fullchain.cer",
                "KeyFile": "/etc/V2bX/cert.key",
                "Email": "v2bx@github.com",
                "Provider": "cloudflare",
                "DNSEnv": {
                    "EnvName": "env1"
                }
            }
        },
EOF
)
    elif [ "$core_type" == "3" ]; then
    node_config=$(cat <<EOF
{
            "Core": "$core",
            "ApiHost": "$ApiHost",
            "ApiKey": "$ApiKey",
            "NodeID": $NodeID,
            "NodeType": "$NodeType",
            "Hysteria2ConfigPath": "/etc/V2bX/hy2config.yaml",
            "Timeout": 30,
            "ListenIP": "",
            "SendIP": "0.0.0.0",
            "DeviceOnlineMinTraffic": 200,
            "MinReportTraffic": 0,
            "CertConfig": {
                "CertMode": "$certmode",
                "RejectUnknownSni": false,
                "CertDomain": "$certdomain",
                "CertFile": "/etc/V2bX/fullchain.cer",
                "KeyFile": "/etc/V2bX/cert.key",
                "Email": "v2bx@github.com",
                "Provider": "cloudflare",
                "DNSEnv": {
                    "EnvName": "env1"
                }
            }
        },
EOF
)
    fi
    nodes_config+=("$node_config")
}

generate_config_file() {
    echo -e "${yellow}V2bX 配置文件生成向导${plain}"
    echo -e "${red}请阅读以下注意事项：${plain}"
    echo -e "${red}1. 目前该功能正处测试阶段${plain}"
    echo -e "${red}2. 生成的配置文件会保存到 /etc/V2bX/config.json${plain}"
    echo -e "${red}3. 原来的配置文件会保存到 /etc/V2bX/config.json.bak${plain}"
    echo -e "${red}4. 目前仅部分支持TLS${plain}"
    echo -e "${red}5. 使用此功能生成的配置文件会自带审计，确定继续？(y/n)${plain}"
    read -rp "请输入：" continue_prompt
    if [[ "$continue_prompt" =~ ^[Nn][Oo]? ]]; then
        exit 0
    fi
    
    nodes_config=()
    first_node=true
    core_xray=false
    core_sing=false
    fixed_api_info=false
    check_api=false
    
    while true; do
        if [ "$first_node" = true ]; then
            read -rp "请输入机场网址(https://example.com)：" ApiHost
            read -rp "请输入面板对接API Key：" ApiKey
            read -rp "是否设置固定的机场网址和API Key？(y/n)" fixed_api
            if [ "$fixed_api" = "y" ] || [ "$fixed_api" = "Y" ]; then
                fixed_api_info=true
                echo -e "${red}成功固定地址${plain}"
            fi
            first_node=false
            add_node_config
        else
            read -rp "是否继续添加节点配置？(回车继续，输入n或no退出)" continue_adding_node
            if [[ "$continue_adding_node" =~ ^[Nn][Oo]? ]]; then
                break
            elif [ "$fixed_api_info" = false ]; then
                read -rp "请输入机场网址：" ApiHost
                read -rp "请输入面板对接API Key：" ApiKey
            fi
            add_node_config
        fi
    done

    # 初始化核心配置数组
    cores_config="["

    # 检查并添加xray核心配置
    if [ "$core_xray" = true ]; then
        cores_config+="
    {
        \"Type\": \"xray\",
        \"Log\": {
            \"Level\": \"error\",
            \"ErrorPath\": \"/etc/V2bX/error.log\"
        },
        \"OutboundConfigPath\": \"/etc/V2bX/custom_outbound.json\",
        \"RouteConfigPath\": \"/etc/V2bX/route.json\"
    },"
    fi

    # 检查并添加sing核心配置
    if [ "$core_sing" = true ]; then
        cores_config+="
    {
        \"Type\": \"sing\",
        \"Log\": {
            \"Level\": \"error\",
            \"Timestamp\": true
        },
        \"NTP\": {
            \"Enable\": false,
            \"Server\": \"time.apple.com\",
            \"ServerPort\": 0
        },
        \"OriginalPath\": \"/etc/V2bX/sing_origin.json\"
    },"
    fi

    # 检查并添加hysteria2核心配置
    if [ "$core_hysteria2" = true ]; then
        cores_config+="
    {
        \"Type\": \"hysteria2\",
        \"Log\": {
            \"Level\": \"error\"
        }
    },"
    fi

    # 移除最后一个逗号并关闭数组
    cores_config+="]"
    cores_config=$(echo "$cores_config" | sed 's/},]$/}]/')

    # 切换到配置文件目录
    cd /etc/V2bX
    
    # 备份旧的配置文件
    mv config.json config.json.bak
    nodes_config_str="${nodes_config[*]}"
    formatted_nodes_config="${nodes_config_str%,}"

    # 创建 config.json 文件
    cat <<EOF > /etc/V2bX/config.json
{
    "Log": {
        "Level": "error",
        "Output": ""
    },
    "Cores": $cores_config,
    "Nodes": [$formatted_nodes_config]
}
EOF
    
    # 创建 custom_outbound.json 文件
    cat <<EOF > /etc/V2bX/custom_outbound.json
    [
        {
            "tag": "IPv4_out",
            "protocol": "freedom",
            "settings": {
                "domainStrategy": "UseIPv4v6"
            }
        },
        {
            "tag": "IPv6_out",
            "protocol": "freedom",
            "settings": {
                "domainStrategy": "UseIPv6"
            }
        },
        {
            "protocol": "blackhole",
            "tag": "block"
        }
    ]
EOF
    
    # 创建 route.json 文件
    cat <<EOF > /etc/V2bX/route.json
    {
        "domainStrategy": "AsIs",
        "rules": [
            {
                "type": "field",
                "outboundTag": "block",
                "ip": [
                    "geoip:private"
                ]
            },
            {
                "type": "field",
                "outboundTag": "block",
                "domain": [
                    "regexp:(api|ps|sv|offnavi|newvector|ulog.imap|newloc)(.map|).(baidu|n.shifen).com",
                    "regexp:(.+.|^)(360|so).(cn|com)",
                    "regexp:(Subject|HELO|SMTP)",
                    "regexp:(torrent|.torrent|peer_id=|info_hash|get_peers|find_node|BitTorrent|announce_peer|announce.php?passkey=)",
                    "regexp:(^.@)(guerrillamail|guerrillamailblock|sharklasers|grr|pokemail|spam4|bccto|chacuo|027168).(info|biz|com|de|net|org|me|la)",
                    "regexp:(.?)(xunlei|sandai|Thunder|XLLiveUD)(.)",
                    "regexp:(..||)(dafahao|mingjinglive|botanwang|minghui|dongtaiwang|falunaz|epochtimes|ntdtv|falundafa|falungong|wujieliulan|zhengjian).(org|com|net)",
                    "regexp:(ed2k|.torrent|peer_id=|announce|info_hash|get_peers|find_node|BitTorrent|announce_peer|announce.php?passkey=|magnet:|xunlei|sandai|Thunder|XLLiveUD|bt_key)",
                    "regexp:(.+.|^)(360).(cn|com|net)",
                    "regexp:(.*.||)(guanjia.qq.com|qqpcmgr|QQPCMGR)",
                    "regexp:(.*.||)(rising|kingsoft|duba|xindubawukong|jinshanduba).(com|net|org)",
                    "regexp:(.*.||)(netvigator|torproject).(com|cn|net|org)",
                    "regexp:(..||)(visa|mycard|gash|beanfun|bank).",
                    "regexp:(.*.||)(gov|12377|12315|talk.news.pts.org|creaders|zhuichaguoji|efcc.org|cyberpolice|aboluowang|tuidang|epochtimes|zhengjian|110.qq|mingjingnews|inmediahk|xinsheng|breakgfw|chengmingmag|jinpianwang|qi-gong|mhradio|edoors|renminbao|soundofhope|xizang-zhiye|bannedbook|ntdtv|12321|secretchina|dajiyuan|boxun|chinadigitaltimes|dwnews|huaglad|oneplusnews|epochweekly|cn.rfi).(cn|com|org|net|club|net|fr|tw|hk|eu|info|me)",
                    "regexp:(.*.||)(miaozhen|cnzz|talkingdata|umeng).(cn|com)",
                    "regexp:(.*.||)(mycard).(com|tw)",
                    "regexp:(.*.||)(gash).(com|tw)",
                    "regexp:(.bank.)",
                    "regexp:(.*.||)(pincong).(rocks)",
                    "regexp:(.*.||)(taobao).(com)",
                    "regexp:(.*.||)(laomoe|jiyou|ssss|lolicp|vv1234|0z|4321q|868123|ksweb|mm126).(com|cloud|fun|cn|gs|xyz|cc)",
                    "regexp:(flows|miaoko).(pages).(dev)"
                ]
            },
            {
                "type": "field",
                "outboundTag": "block",
                "ip": [
                    "127.0.0.1/32",
                    "10.0.0.0/8",
                    "fc00::/7",
                    "fe80::/10",
                    "172.16.0.0/12"
                ]
            },
            {
                "type": "field",
                "outboundTag": "block",
                "protocol": [
                    "bittorrent"
                ]
            }
        ]
    }
EOF

    ipv6_support=$(check_ipv6_support)
    dnsstrategy="ipv4_only"
    if [ "$ipv6_support" -eq 1 ]; then
        dnsstrategy="prefer_ipv4"
    fi
    # 创建 sing_origin.json 文件
    cat <<EOF > /etc/V2bX/sing_origin.json
{
  "dns": {
    "servers": [
      {
        "tag": "cf",
        "address": "1.1.1.1"
      }
    ],
    "strategy": "$dnsstrategy"
  },
  "outbounds": [
    {
      "tag": "direct",
      "type": "direct",
      "domain_resolver": {
        "server": "cf",
        "strategy": "$dnsstrategy"
      }
    },
    {
      "type": "block",
      "tag": "block"
    }
  ],
  "route": {
    "rules": [
      {
        "ip_is_private": true,
        "outbound": "block"
      },
      {
        "domain_regex": [
            "(api|ps|sv|offnavi|newvector|ulog.imap|newloc)(.map|).(baidu|n.shifen).com",
            "(.+.|^)(360|so).(cn|com)",
            "(Subject|HELO|SMTP)",
            "(torrent|.torrent|peer_id=|info_hash|get_peers|find_node|BitTorrent|announce_peer|announce.php?passkey=)",
            "(^.@)(guerrillamail|guerrillamailblock|sharklasers|grr|pokemail|spam4|bccto|chacuo|027168).(info|biz|com|de|net|org|me|la)",
            "(.?)(xunlei|sandai|Thunder|XLLiveUD)(.)",
            "(..||)(dafahao|mingjinglive|botanwang|minghui|dongtaiwang|falunaz|epochtimes|ntdtv|falundafa|falungong|wujieliulan|zhengjian).(org|com|net)",
            "(ed2k|.torrent|peer_id=|announce|info_hash|get_peers|find_node|BitTorrent|announce_peer|announce.php?passkey=|magnet:|xunlei|sandai|Thunder|XLLiveUD|bt_key)",
            "(.+.|^)(360).(cn|com|net)",
            "(.*.||)(guanjia.qq.com|qqpcmgr|QQPCMGR)",
            "(.*.||)(rising|kingsoft|duba|xindubawukong|jinshanduba).(com|net|org)",
            "(.*.||)(netvigator|torproject).(com|cn|net|org)",
            "(..||)(visa|mycard|gash|beanfun|bank).",
            "(.*.||)(gov|12377|12315|talk.news.pts.org|creaders|zhuichaguoji|efcc.org|cyberpolice|aboluowang|tuidang|epochtimes|zhengjian|110.qq|mingjingnews|inmediahk|xinsheng|breakgfw|chengmingmag|jinpianwang|qi-gong|mhradio|edoors|renminbao|soundofhope|xizang-zhiye|bannedbook|ntdtv|12321|secretchina|dajiyuan|boxun|chinadigitaltimes|dwnews|huaglad|oneplusnews|epochweekly|cn.rfi).(cn|com|org|net|club|net|fr|tw|hk|eu|info|me)",
            "(.*.||)(miaozhen|cnzz|talkingdata|umeng).(cn|com)",
            "(.*.||)(mycard).(com|tw)",
            "(.*.||)(gash).(com|tw)",
            "(.bank.)",
            "(.*.||)(pincong).(rocks)",
            "(.*.||)(taobao).(com)",
            "(.*.||)(laomoe|jiyou|ssss|lolicp|vv1234|0z|4321q|868123|ksweb|mm126).(com|cloud|fun|cn|gs|xyz|cc)",
            "(flows|miaoko).(pages).(dev)"
        ],
        "outbound": "block"
      },
      {
        "outbound": "direct",
        "network": [
          "udp","tcp"
        ]
      }
    ]
  },
  "experimental": {
    "cache_file": {
      "enabled": true
    }
  }
}
EOF

    # 创建 hy2config.yaml 文件           
    cat <<EOF > /etc/V2bX/hy2config.yaml
quic:
  initStreamReceiveWindow: 8388608
  maxStreamReceiveWindow: 8388608
  initConnReceiveWindow: 20971520
  maxConnReceiveWindow: 20971520
  maxIdleTimeout: 30s
  maxIncomingStreams: 1024
  disablePathMTUDiscovery: false
ignoreClientBandwidth: false
disableUDP: false
udpIdleTimeout: 60s
resolver:
  type: system
acl:
  inline:
    - direct(geosite:google)
    - reject(geosite:cn)
    - reject(geoip:cn)
masquerade:
  type: 404
EOF
    echo -e "${green}V2bX 配置文件生成完成，正在重新启动 V2bX 服务${plain}"
    restart 0
    if [[ "$(chain_conf_get ENABLED)" == "1" ]] && declare -F chain_sync >/dev/null 2>&1; then
        echo -e "${yellow}检测到链式代理已开启，正在重新注入 sing_origin.json ...${plain}"
        chain_sync force
    fi
    before_show_menu
}

# 放开防火墙端口
open_ports() {
    systemctl stop firewalld.service 2>/dev/null
    systemctl disable firewalld.service 2>/dev/null
    setenforce 0 2>/dev/null
    ufw disable 2>/dev/null
    iptables -P INPUT ACCEPT 2>/dev/null
    iptables -P FORWARD ACCEPT 2>/dev/null
    iptables -P OUTPUT ACCEPT 2>/dev/null
    iptables -t nat -F 2>/dev/null
    iptables -t mangle -F 2>/dev/null
    iptables -F 2>/dev/null
    iptables -X 2>/dev/null
    netfilter-persistent save 2>/dev/null
    echo -e "${green}放开防火墙端口成功！${plain}"
}

# ---------------------------------------------------------------------------
# singbox 链式代理：定时拉取代理列表，写进 sing_origin.json 的出站，重启生效
# 只增删 tag 以 chain- 开头的出站与规则，其余键原样保留
# ---------------------------------------------------------------------------
CHAIN_CONF="/etc/V2bX/chain_proxy.conf"
CHAIN_ORIGIN="/etc/V2bX/sing_origin.json"
CHAIN_LOG="/etc/V2bX/chain_sync.log"
CHAIN_PY="/etc/V2bX/chain_apply.py"
CHAIN_LOCK="/var/lock/V2bX-chain.lock"
CHAIN_CRON_TAG="V2bX-chain-sync"
CHAIN_DEFAULT_URL="https://raw.githubusercontent.com/maximilianfeix/free-proxy-list/main/all.txt"
CHAIN_PICK=90
CHAIN_PER_SCHEME=10

chain_conf_get() {
    [[ -f "$CHAIN_CONF" ]] || return 1
    awk -F= -v k="$1" '$1==k { sub(/^[^=]*=/, ""); print; exit }' "$CHAIN_CONF" 2>/dev/null
}

chain_conf_set() {
    local key="$1" value="$2" tmp
    mkdir -p /etc/V2bX 2>/dev/null
    tmp=$(mktemp)
    if [[ -f "$CHAIN_CONF" ]]; then
        awk -F= -v k="$key" '$1!=k' "$CHAIN_CONF" > "$tmp"
    fi
    printf '%s=%s\n' "$key" "$value" >> "$tmp"
    chmod 600 "$tmp" 2>/dev/null
    mv -f "$tmp" "$CHAIN_CONF"
}

chain_ensure_python() {
    command -v python3 >/dev/null 2>&1 && return 0
    echo -e "${yellow}未检测到 python3，正在尝试安装 ...${plain}"
    case "${release}" in
        alpine) apk add --no-cache python3 >/dev/null 2>&1 ;;
        centos) yum install -y python3 >/dev/null 2>&1 ;;
        arch) pacman -S --noconfirm --needed python >/dev/null 2>&1 ;;
        *) apt-get update -y >/dev/null 2>&1; apt-get install -y python3 >/dev/null 2>&1 ;;
    esac
    command -v python3 >/dev/null 2>&1 && return 0
    echo -e "${red}缺少 python3，无法改写配置，请先安装后重试${plain}"
    return 1
}

chain_write_py() {
    mkdir -p /etc/V2bX 2>/dev/null
    command -v python3 >/dev/null 2>&1 || {
        echo -e "${red}缺少 python3，无法生成解析器${plain}"
        return 1
    }
    local prev=""
    if [[ -f "$CHAIN_PY" ]]; then
        prev=$(mktemp)
        cp -p "$CHAIN_PY" "$prev" 2>/dev/null
    fi
    cat <<'CHAIN_PY_EOF' > "$CHAIN_PY"
#!/usr/bin/env python3
"""V2bX 链式代理配置器（全协议版）。

把代理列表 / 节点分享链接转成 sing-box 出站并注入 sing_origin.json：
只增删 tag 以 chain- 开头的出站、以及 outbound 指向它们的规则，
其余键原样保留，重复执行结果一致。
"""

import argparse
import base64
import ipaddress
import json
import re
import sys
from collections import Counter
from urllib.parse import parse_qs, unquote, urlsplit

CHAIN_PREFIX = "chain-"
AUTO_TAG = "chain-auto"
UDP_TAG = "chain-udp"
PROBE_URL = "http://cp.cloudflare.com/generate_204"
PROBE_INTERVAL = "3m"
IDLE_TIMEOUT = "30m"
# 域名出站用的解析器标签，由 pick_resolver() 从现有 dns.servers 里取，空则不写该字段
RESOLVER_TAG = None

LINE_RE = re.compile(
    r"^(?:(?P<scheme>[A-Za-z][A-Za-z0-9+.\-]*)://)?"
    r"(?:(?P<userinfo>[^@\s/]+)@)?"
    r"(?P<host>\[[0-9A-Fa-f:.]+\]|[^\s:/?#]+):(?P<port>\d{1,5})"
    r"(?:[/?#]\S*)?$"
)

# 分享链接（不含 http/https，避免把订阅地址、官网链接当成代理抓进来）
LINK_RE = re.compile(
    r"(?i)\b(?:vmess|vless|ss|trojan|socks(?:5h|5|4a|4)?|"
    r"hysteria2|hy2|tuic|anytls|"
    r"ssr|naive|wireguard|wg|ssh|tor|shadowtls|hysteria)://[^\s<>'\"]+"
)

SCHEME_ALIAS = {
    "vmess": "vmess",
    "vless": "vless",
    "ss": "ss",
    "trojan": "trojan",
    "socks": "socks5",
    "socks5": "socks5",
    "socks5h": "socks5",
    "socks4": "socks4",
    "socks4a": "socks4a",
    "hysteria2": "hysteria2",
    "hy2": "hysteria2",
    "tuic": "tuic",
    "anytls": "anytls",
}

# 匹配到但明确跳过：写进配置会让 V2bX 启动失败
SKIP_REASONS = {
    "ssr": "sing-box 1.6 起已移除 shadowsocksr",
    "naive": "本版未编译 naive 出站",
    "wireguard": "需预置密钥对，公开链接不含",
    "ssh": "需登录凭据与动态转发",
    "tor": "需外部 tor 进程，且无 server/port",
    "shadowtls": "仅伪装层，必须搭配内层出站",
    "hysteria": "旧版协议，无可靠分享链接",
}
SKIP_ALIAS = {"wg": "wireguard"}

# 匿名代理：同 host:port 多协议时保留能力最强的那个
ANON_SCHEMES = {"http", "https", "socks4", "socks4a", "socks5"}
PRIORITY = {
    "socks5": 5, "socks4a": 4, "socks4": 3, "https": 2, "http": 1,
    "vmess": 6, "vless": 6, "trojan": 6, "ss": 6,
    "hysteria2": 6, "tuic": 6, "anytls": 6,
}

# sing-box 1.13 出站字段白名单：未知字段会让 json.UnmarshalExtendedContext 报错
COMMON_KEYS = {"tag", "type", "server", "server_port", "domain_resolver"}
TYPE_KEYS = {
    "http": {"username", "password", "tls", "path", "headers"},
    "socks": {"version", "username", "password", "network", "udp_over_tcp"},
    "vmess": {"uuid", "security", "alter_id", "network", "tls", "transport",
              "packet_encoding", "multiplex", "global_padding", "authenticated_length"},
    "vless": {"uuid", "flow", "network", "tls", "transport", "packet_encoding", "multiplex"},
    "trojan": {"password", "network", "tls", "transport", "multiplex"},
    "shadowsocks": {"method", "password", "plugin", "plugin_opts", "network",
                    "udp_over_tcp", "multiplex"},
    "hysteria2": {"server_ports", "hop_interval", "up_mbps", "down_mbps", "obfs",
                  "password", "network", "tls", "brutal_debug"},
    "tuic": {"uuid", "password", "congestion_control", "udp_relay_mode",
             "udp_over_stream", "zero_rtt_handshake", "heartbeat", "network", "tls"},
    "anytls": {"password", "idle_session_check_interval", "idle_session_timeout",
               "min_idle_session", "tls"},
}
TLS_KEYS = {"enabled", "server_name", "insecure", "alpn", "utls", "reality", "ech"}
UTLS_KEYS = {"enabled", "fingerprint"}
REALITY_KEYS = {"enabled", "public_key", "short_id"}
TRANSPORT_KEYS = {"type", "path", "headers", "host", "method", "service_name",
                  "max_early_data", "early_data_header_name", "idle_timeout",
                  "ping_timeout", "permit_without_stream"}
OBFS_KEYS = {"type", "password"}
VMESS_SECURITY = {"auto", "none", "zero", "aes-128-gcm", "chacha20-poly1305"}
VLESS_FLOW = "xtls-rprx-vision"
TUIC_CC = {"bbr", "cubic", "new_reno"}


class ParseError(ValueError):
    pass


# --------------------------------------------------------------------------
# 基础工具（移植自桌面 parse_nodes.py 的纯标准库部分）
# --------------------------------------------------------------------------

def decode_base64_text(value):
    cleaned = re.sub(r"\s+", "", value.strip())
    cleaned = cleaned.replace("-", "+").replace("_", "/")
    cleaned += "=" * (-len(cleaned) % 4)
    try:
        data = base64.b64decode(cleaned, validate=False)
    except Exception as exc:
        raise ParseError("invalid base64: %s" % exc)
    for encoding in ("utf-8", "utf-8-sig", "gb18030"):
        try:
            return data.decode(encoding)
        except UnicodeDecodeError:
            continue
    return data.decode("utf-8", errors="replace")


def is_truthy(value):
    if isinstance(value, bool):
        return value
    if value is None:
        return False
    return str(value).strip().lower() in {"1", "true", "yes", "y", "on"}


def to_int(value, default=0):
    try:
        return int(str(value).strip())
    except (TypeError, ValueError):
        return default


def split_csv(value):
    if not value:
        return []
    return [item.strip() for item in value.split(",") if item.strip()]


def get_query_value(query, *names):
    for name in names:
        values = query.get(name)
        if values:
            return values[-1]
    return ""


def split_host_port(value):
    value = value.strip()
    if value.startswith("["):
        end = value.find("]")
        if end == -1:
            raise ParseError("invalid IPv6 host")
        host = value[1:end]
        rest = value[end + 1:]
        if not rest.startswith(":"):
            raise ParseError("missing port")
        return host, to_int(rest[1:])
    if ":" not in value:
        raise ParseError("missing port")
    host, port = value.rsplit(":", 1)
    if not host:
        raise ParseError("missing host")
    return host, to_int(port)


def split_fragment(value):
    if "#" not in value:
        return value, ""
    main, fragment = value.split("#", 1)
    return main, fragment


def split_query(value):
    if "?" not in value:
        return value, ""
    main, query = value.split("?", 1)
    return main, query


def decode_base64_or_plain(value):
    decoded_value = unquote(value)
    if ":" in decoded_value:
        return decoded_value
    return decode_base64_text(decoded_value)


def is_printable_ascii(value):
    return all(32 <= ord(char) < 127 for char in value)


def decode_base64_userinfo(value):
    if not value or ":" in value:
        return value
    token = value.strip()
    if len(token) < 8 or not re.match(r"^[A-Za-z0-9+/=_-]+$", token):
        return value
    try:
        decoded = decode_base64_text(token)
    except ParseError:
        return value
    if ":" not in decoded or not is_printable_ascii(decoded):
        return value
    return decoded


def split_socks_credentials(userinfo):
    if not userinfo:
        return "", ""
    decoded = decode_base64_userinfo(unquote(userinfo))
    username, _, password = decoded.partition(":")
    return username.strip(), password


def restore_base64_body(main):
    if not main or "@" in main or not re.match(r"^[A-Za-z0-9+/=_-]+$", main):
        return main
    try:
        decoded = decode_base64_text(main)
    except ParseError:
        return main
    if "@" in decoded and is_printable_ascii(decoded):
        return decoded
    return main


def build_tls(security, server_name="", insecure=None, alpn="",
              fingerprint="", reality_public_key="", reality_short_id=""):
    security = (security or "").lower()
    if security not in {"tls", "reality"}:
        return None
    tls = {"enabled": True}
    if server_name:
        tls["server_name"] = server_name
    if is_truthy(insecure):
        tls["insecure"] = True
    alpn_values = split_csv(alpn)
    if alpn_values:
        tls["alpn"] = alpn_values
    fingerprint = (fingerprint or "").strip()
    if fingerprint and fingerprint.lower() != "none":
        tls["utls"] = {"enabled": True, "fingerprint": fingerprint}
    if security == "reality" and reality_public_key and reality_short_id:
        tls["reality"] = {"enabled": True,
                          "public_key": reality_public_key,
                          "short_id": reality_short_id}
    return tls


def build_transport(network, host="", path="", header_type="", service_name=""):
    network = (network or "tcp").lower()
    header_type = (header_type or "").lower()
    host = host.strip()
    path = path.strip()
    if network in {"ws", "websocket"}:
        transport = {"type": "ws"}
        if path:
            transport["path"] = path
        if host:
            transport["headers"] = {"Host": host}
        return transport
    if network in {"http", "h2"} or (network == "tcp" and header_type == "http"):
        transport = {"type": "http"}
        hosts = split_csv(host)
        if hosts:
            transport["host"] = hosts
        if path:
            transport["path"] = path
        return transport
    if network == "grpc":
        transport = {"type": "grpc"}
        name = service_name or path.lstrip("/")
        if name:
            transport["service_name"] = name
        return transport
    if network == "httpupgrade":
        transport = {"type": "httpupgrade"}
        if path:
            transport["path"] = path
        if host:
            transport["host"] = host
        return transport
    return None


def is_ip_literal(host):
    try:
        ipaddress.ip_address(host)
        return True
    except ValueError:
        return False


def check_host_port(host, port):
    host = (host or "").strip().strip("[]")
    if not host:
        raise ParseError("missing server")
    if is_ip_literal(host):
        if not ipaddress.ip_address(host).is_global:
            raise ParseError("private address")
    else:
        if not re.match(r"^[A-Za-z0-9._\-]+$", host):
            raise ParseError("invalid host")
        if host.lower() in {"localhost", "localhost.localdomain"}:
            raise ParseError("loopback host")
    if not 1 <= port <= 65535:
        raise ParseError("port out of range")
    return host, port


def sanitize(outbound):
    """只保留 sing-box option 里真实存在的键，避免严格解析报错。"""
    if not isinstance(outbound, dict):
        return outbound, []
    if outbound.get("type") in {"urltest", "selector"}:
        return dict(outbound), []
    allowed = COMMON_KEYS | TYPE_KEYS.get(outbound.get("type"), set())
    clean, dropped = {}, []
    for key, value in outbound.items():
        if key not in allowed:
            dropped.append(key)
            continue
        if key == "tls" and isinstance(value, dict):
            value, sub = _filter_named(value, TLS_KEYS)
            dropped.extend("tls." + item for item in sub)
            for child, keys in (("utls", UTLS_KEYS), ("reality", REALITY_KEYS)):
                if isinstance(value.get(child), dict):
                    value[child], sub = _filter_named(value[child], keys)
                    dropped.extend("tls.%s.%s" % (child, item) for item in sub)
        elif key == "transport" and isinstance(value, dict):
            value, sub = _filter_named(value, TRANSPORT_KEYS)
            dropped.extend("transport." + item for item in sub)
        elif key == "obfs" and isinstance(value, dict):
            value, sub = _filter_named(value, OBFS_KEYS)
            dropped.extend("obfs." + item for item in sub)
        clean[key] = value
    return clean, dropped


def _filter_named(value, keys):
    clean = {}
    dropped = []
    for key, item in value.items():
        if key in keys:
            clean[key] = item
        else:
            dropped.append(key)
    return clean, dropped


# --------------------------------------------------------------------------
# 各协议解析：返回 item（不含 tag 的 outbound + 元信息）
# --------------------------------------------------------------------------

def _item(scheme, host, port, outbound, udp=False, cred=""):
    host, port = check_host_port(host, port)
    outbound["server"] = host
    outbound["server_port"] = port
    # 域名出站需显式指定解析器；标签取自现有 dns.servers，取不到就不写（走 sing-box 默认）
    if RESOLVER_TAG and not is_ip_literal(host):
        outbound["domain_resolver"] = RESOLVER_TAG
    udp = bool(udp)
    if outbound.get("network") == ["tcp"]:
        udp = False
    return {"scheme": scheme, "host": host, "port": port,
            "outbound": outbound, "udp": udp, "cred": cred}


def parse_vmess(link):
    payload = link.split("://", 1)[1]
    payload, _fragment = split_fragment(payload)
    try:
        data = json.loads(decode_base64_text(payload))
    except (ValueError, ParseError) as exc:
        raise ParseError("invalid vmess json: %s" % exc)
    network = str(data.get("net") or "tcp").lower()
    security = str(data.get("scy") or "auto").lower()
    outbound = {
        "type": "vmess",
        "uuid": str(data.get("id") or ""),
        "security": security if security in VMESS_SECURITY else "auto",
        "alter_id": 0,
    }
    if network == "tcp":
        outbound["network"] = ["tcp"]
    tls = build_tls(str(data.get("tls") or ""),
                    server_name=str(data.get("sni") or ""),
                    insecure=data.get("insecure"),
                    alpn=str(data.get("alpn") or ""),
                    fingerprint=str(data.get("fp") or ""))
    if tls:
        outbound["tls"] = tls
    transport = build_transport(
        network, host=str(data.get("host") or ""),
        path=str(data.get("path") or ""),
        header_type=str(data.get("type") or ""))
    if transport:
        outbound["transport"] = transport
    return _item("vmess", str(data.get("add") or ""), to_int(data.get("port")),
                 outbound, udp=True, cred=outbound["uuid"])


def parse_ss(link):
    rest = link.split("://", 1)[1]
    main, _fragment = split_fragment(rest)
    main, query_text = split_query(main)
    query = parse_qs(query_text, keep_blank_values=True)
    if "@" in main:
        userinfo, host_port = main.rsplit("@", 1)
        method_password = decode_base64_or_plain(userinfo)
    else:
        decoded = decode_base64_text(main)
        if "@" not in decoded:
            raise ParseError("missing host in shadowsocks link")
        method_password, host_port = decoded.rsplit("@", 1)
    if ":" not in method_password:
        raise ParseError("missing method or password in shadowsocks link")
    method, password = method_password.split(":", 1)
    host, port = split_host_port(host_port)
    outbound = {"type": "shadowsocks",
                "method": unquote(method), "password": unquote(password)}
    plugin = get_query_value(query, "plugin")
    if plugin:
        plugin_name, _, plugin_opts = plugin.partition(";")
        outbound["plugin"] = plugin_name
        if plugin_opts:
            outbound["plugin_opts"] = plugin_opts
    return _item("ss", unquote(host), port, outbound, udp=True,
                 cred=outbound["password"])


def parse_vless(link):
    parsed = urlsplit(link)
    query = parse_qs(parsed.query, keep_blank_values=True)
    network = (get_query_value(query, "type") or "tcp").lower()
    outbound = {"type": "vless", "uuid": unquote(parsed.username or "")}
    if network == "tcp":
        outbound["network"] = ["tcp"]
    flow = get_query_value(query, "flow")
    if flow == VLESS_FLOW:
        outbound["flow"] = flow
    tls = build_tls(get_query_value(query, "security"),
                    server_name=get_query_value(query, "sni", "peer"),
                    insecure=get_query_value(query, "allowInsecure", "insecure"),
                    alpn=get_query_value(query, "alpn"),
                    fingerprint=get_query_value(query, "fp", "fingerprint"),
                    reality_public_key=get_query_value(query, "pbk", "publicKey"),
                    reality_short_id=get_query_value(query, "sid", "shortId"))
    if tls:
        outbound["tls"] = tls
    transport = build_transport(
        network, host=get_query_value(query, "host"),
        path=get_query_value(query, "path"),
        header_type=get_query_value(query, "headerType"),
        service_name=get_query_value(query, "serviceName", "service_name"))
    if transport:
        outbound["transport"] = transport
    return _item("vless", parsed.hostname or "", parsed.port or 0,
                 outbound, udp=True, cred=outbound["uuid"])


def parse_trojan(link):
    parsed = urlsplit(link)
    query = parse_qs(parsed.query, keep_blank_values=True)
    network = (get_query_value(query, "type") or "tcp").lower()
    outbound = {"type": "trojan", "password": unquote(parsed.username or "")}
    if network == "tcp":
        outbound["network"] = ["tcp"]
    tls = build_tls(get_query_value(query, "security") or "tls",
                    server_name=get_query_value(query, "sni", "peer"),
                    insecure=get_query_value(query, "allowInsecure", "insecure"),
                    alpn=get_query_value(query, "alpn"),
                    fingerprint=get_query_value(query, "fp", "fingerprint"))
    if tls:
        outbound["tls"] = tls
    transport = build_transport(
        network, host=get_query_value(query, "host"),
        path=get_query_value(query, "path"),
        header_type=get_query_value(query, "headerType"),
        service_name=get_query_value(query, "serviceName", "service_name"))
    if transport:
        outbound["transport"] = transport
    return _item("trojan", parsed.hostname or "", parsed.port or 0,
                 outbound, udp=True, cred=outbound["password"])


def parse_socks(link, scheme):
    rest = link.split("://", 1)[1]
    main, _fragment = split_fragment(rest)
    main, query_text = split_query(main)
    query = parse_qs(query_text, keep_blank_values=True)
    main = restore_base64_body(main)
    if "@" in main:
        userinfo, host_port = main.rsplit("@", 1)
    else:
        userinfo, host_port = "", main
    username, password = split_socks_credentials(userinfo)
    host, port = split_host_port(host_port)
    version = {"socks4": "4", "socks4a": "4a"}.get(scheme) or "5"
    outbound = {"type": "socks", "version": version}
    if username:
        outbound["username"] = username
    if password:
        outbound["password"] = password
    if version in {"4", "4a"}:
        outbound["network"] = ["tcp"]
    return _item(scheme, unquote(host), port, outbound,
                 udp=version == "5", cred=password)


def parse_hysteria2(link):
    parsed = urlsplit(link)
    query = parse_qs(parsed.query, keep_blank_values=True)
    auth = unquote(parsed.username or "")
    if parsed.password:
        auth = auth + ":" + unquote(parsed.password)
    if not auth:
        raise ParseError("missing password")
    outbound = {"type": "hysteria2", "password": auth}
    obfs = get_query_value(query, "obfs")
    if obfs:
        outbound["obfs"] = {"type": obfs,
                            "password": get_query_value(query, "obfs-password",
                                                        "obfs_password")}
    tls = {"enabled": True}
    sni = get_query_value(query, "sni")
    if sni:
        tls["server_name"] = sni
    if is_truthy(get_query_value(query, "insecure", "allowInsecure")):
        tls["insecure"] = True
    alpn = split_csv(get_query_value(query, "alpn"))
    if alpn:
        tls["alpn"] = alpn
    outbound["tls"] = tls
    return _item("hysteria2", parsed.hostname or "", parsed.port or 443,
                 outbound, udp=False, cred=auth)


def parse_tuic(link):
    parsed = urlsplit(link)
    query = parse_qs(parsed.query, keep_blank_values=True)
    uuid = unquote(parsed.username or "")
    password = unquote(parsed.password or "")
    if not uuid or not password:
        raise ParseError("missing uuid or password")
    if not re.match(r"^[0-9a-fA-F\-]{16,}$", uuid):
        raise ParseError("invalid uuid")
    outbound = {"type": "tuic", "uuid": uuid, "password": password}
    cc = (get_query_value(query, "congestion_control",
                          "congestion-controller") or "bbr").lower()
    outbound["congestion_control"] = cc if cc in TUIC_CC else "bbr"
    relay = get_query_value(query, "udp_relay_mode")
    if relay in {"native", "quic"}:
        outbound["udp_relay_mode"] = relay
    tls = {"enabled": True}
    sni = get_query_value(query, "sni")
    if sni:
        tls["server_name"] = sni
    if is_truthy(get_query_value(query, "allowInsecure", "insecure")):
        tls["insecure"] = True
    alpn = split_csv(get_query_value(query, "alpn"))
    if alpn:
        tls["alpn"] = alpn
    outbound["tls"] = tls
    return _item("tuic", parsed.hostname or "", parsed.port or 443,
                 outbound, udp=False, cred=uuid + ":" + password)


def parse_anytls(link):
    parsed = urlsplit(link)
    query = parse_qs(parsed.query, keep_blank_values=True)
    password = unquote(parsed.username or "")
    if not password:
        raise ParseError("missing password")
    outbound = {"type": "anytls", "password": password}
    tls = {"enabled": True}
    sni = get_query_value(query, "sni")
    if sni:
        tls["server_name"] = sni
    if is_truthy(get_query_value(query, "insecure", "allowInsecure")):
        tls["insecure"] = True
    alpn = split_csv(get_query_value(query, "alpn"))
    if alpn:
        tls["alpn"] = alpn
    outbound["tls"] = tls
    return _item("anytls", parsed.hostname or "", parsed.port or 443,
                 outbound, udp=False, cred=password)


def validate(outbound):
    if not outbound.get("server"):
        raise ParseError("missing server")
    if not outbound.get("server_port"):
        raise ParseError("missing server port")
    proxy_type = outbound.get("type")
    if proxy_type in {"vmess", "vless", "tuic"} and not outbound.get("uuid"):
        raise ParseError("missing uuid")
    if proxy_type == "shadowsocks" and (
            not outbound.get("method") or not outbound.get("password")):
        raise ParseError("missing method or password")
    if proxy_type in {"trojan", "hysteria2", "anytls"} and not outbound.get("password"):
        raise ParseError("missing password")


PARSERS = {
    "vmess": lambda link: parse_vmess(link),
    "vless": lambda link: parse_vless(link),
    "ss": lambda link: parse_ss(link),
    "trojan": lambda link: parse_trojan(link),
    "hysteria2": lambda link: parse_hysteria2(link),
    "tuic": lambda link: parse_tuic(link),
    "anytls": lambda link: parse_anytls(link),
}


# --------------------------------------------------------------------------
# 输入层：逐行 ip:port + 分享链接混排 + 整段 base64 订阅
# --------------------------------------------------------------------------

def parse_line(line):
    """纯 ip:port 列表路径：只认 IP，避免把网页 URL 当成代理。"""
    line = line.strip().lstrip("\ufeff").strip()
    if not line or line.startswith("#") or line.startswith("//"):
        return None
    match = LINE_RE.match(line)
    if not match:
        return None
    raw_scheme = (match.group("scheme") or "").lower()
    if raw_scheme:
        scheme = {"http": "http", "https": "https",
                  "socks": "socks5", "socks5": "socks5", "socks5h": "socks5",
                  "socks4": "socks4", "socks4a": "socks4a"}.get(raw_scheme)
        if scheme is None:
            return None
    else:
        scheme = "http"
    host = match.group("host").strip("[]")
    port = int(match.group("port"))
    try:
        address = ipaddress.ip_address(host)
    except ValueError:
        return None
    if not address.is_global or not 1 <= port <= 65535:
        return None
    username = password = ""
    userinfo = match.group("userinfo") or ""
    if userinfo:
        username, _, password = userinfo.partition(":")
        username = unquote(username)
        password = unquote(password)
    if scheme in {"http", "https"}:
        outbound = {"type": "http", "server": host, "server_port": port}
        if scheme == "https":
            outbound["tls"] = {"enabled": True, "server_name": host,
                               "insecure": True}
        if username:
            outbound["username"] = username
            outbound["password"] = password
        udp = False
    else:
        outbound = {"type": "socks", "server": host, "server_port": port}
        if scheme == "socks4":
            outbound["version"] = "4"
        elif scheme == "socks4a":
            outbound["version"] = "4a"
        else:
            outbound["version"] = "5"
            if username:
                outbound["username"] = username
                outbound["password"] = password
        if scheme in {"socks4", "socks4a"}:
            outbound["network"] = ["tcp"]
        udp = scheme == "socks5"
    return {"scheme": scheme, "host": host, "port": port,
            "outbound": outbound, "udp": udp, "cred": password}


def find_links(text):
    links, seen = [], set()
    for match in LINK_RE.finditer(text):
        link = match.group(0).strip().rstrip("),;")
        if link and link not in seen:
            seen.add(link)
            links.append(link)
    if links:
        return links
    try:
        decoded = decode_base64_text(text)
    except ParseError:
        return []
    for match in LINK_RE.finditer(decoded):
        link = match.group(0).strip().rstrip("),;")
        if link and link not in seen:
            seen.add(link)
            links.append(link)
    return links


def parse_link(link):
    scheme = link.split("://", 1)[0].lower()
    if scheme in SKIP_ALIAS:
        scheme = SKIP_ALIAS[scheme]
    if scheme in SKIP_REASONS:
        return None, scheme, "skip"
    normalized = SCHEME_ALIAS.get(scheme)
    if not normalized:
        return None, "unknown", "skip"
    try:
        if scheme in {"socks", "socks4", "socks4a", "socks5", "socks5h"}:
            item = parse_socks(link, normalized)
        else:
            item = PARSERS[normalized](link)
        validate(item["outbound"])
        return item, None, None
    except Exception as exc:
        return None, normalized, "invalid:%s" % exc


def collect(lines):
    text = "\n".join(lines)
    links = find_links(text)
    link_set = set(links)
    items, skipped, errors = [], Counter(), Counter()
    for link in links:
        item, key, status = parse_link(link)
        if item is not None:
            items.append(item)
        elif status == "skip":
            skipped[key] += 1
        else:
            errors[str(status)] += 1
    for line in lines:
        stripped = line.strip()
        if not stripped or stripped in link_set:
            continue
        item = parse_line(stripped)
        if item is not None:
            items.append(item)
    return items, skipped, errors


def dedup(items):
    """匿名代理按 host:port 选优；带凭据的节点按 host+port+协议+凭据去重。"""
    anon, seen, result = {}, set(), []
    for item in items:
        scheme = item["scheme"]
        if scheme in ANON_SCHEMES:
            key = ("anon", item["host"], item["port"])
            if key in anon:
                index = anon[key]
                if PRIORITY.get(scheme, 0) > PRIORITY.get(result[index]["scheme"], 0):
                    result[index] = item
                continue
            anon[key] = len(result)
        else:
            key = ("cred", item["host"], item["port"], scheme, item["cred"])
            if key in seen:
                continue
            seen.add(key)
        result.append(item)
    return result


def pick(items, limit, per_scheme):
    """按协议分桶后轮转取，保证每种协议都分得到名额。"""
    buckets = {}
    for item in dedup(items):
        buckets.setdefault(item["scheme"], []).append(item)
    schemes = list(buckets)
    counts = Counter()
    picked = []
    while len(picked) < limit:
        progress = False
        for scheme in schemes:
            bucket = buckets[scheme]
            if bucket and counts[scheme] < per_scheme and len(picked) < limit:
                picked.append(bucket.pop(0))
                counts[scheme] += 1
                progress = True
        if not progress:
            break
    return picked


# --------------------------------------------------------------------------
# 出站构建与配置注入
# --------------------------------------------------------------------------

def build_group(tag, tags):
    return {"tag": tag, "type": "urltest", "outbounds": tags,
            "url": PROBE_URL, "interval": PROBE_INTERVAL,
            "tolerance": 50, "idle_timeout": IDLE_TIMEOUT}


def derive(picked):
    outbounds, tags, udp_tags = [], [], []
    for index, item in enumerate(picked, start=1):
        tag = "%s%d" % (CHAIN_PREFIX, index)
        outbound = dict(item["outbound"])
        outbound["tag"] = tag
        outbounds.append(outbound)
        tags.append(tag)
        if item["udp"]:
            udp_tags.append(tag)
    outbounds.append(build_group(AUTO_TAG, tags))
    if udp_tags:
        outbounds.append(build_group(UDP_TAG, udp_tags))
    rules = [{"network": ["tcp"], "outbound": AUTO_TAG}]
    if udp_tags:
        rules.append({"network": ["udp"], "outbound": UDP_TAG})
    return outbounds, rules


def is_catchall(rule):
    if not isinstance(rule, dict):
        return False
    if set(rule) - {"outbound", "network", "action"}:
        return False
    if rule.get("action") not in (None, "route", "direct"):
        return False
    network = rule.get("network")
    if network is None:
        return True
    if isinstance(network, str):
        network = [network]
    if not isinstance(network, list):
        return False
    return {"tcp", "udp"} <= {str(item).lower() for item in network}


def is_chain_tag(value):
    # 只认自己写进去的 tag，避免误删用户自建的 chain-xxx
    return bool(re.match(r"^chain-(?:\d+|auto|udp)$", str(value)))


def is_chain_outbound(outbound):
    return isinstance(outbound, dict) and is_chain_tag(outbound.get("tag", ""))


def is_chain_rule(rule):
    return isinstance(rule, dict) and is_chain_tag(rule.get("outbound", ""))


def merge(config, outbounds, rules):
    kept = config.get("outbounds")
    if not isinstance(kept, list):
        kept = []
    config["outbounds"] = [item for item in kept if not is_chain_outbound(item)] + outbounds

    route = config.get("route")
    if not isinstance(route, dict):
        route = {}
        config["route"] = route
    current = route.get("rules")
    if not isinstance(current, list):
        current = []
    clean = [item for item in current if not is_chain_rule(item)]
    position = len(clean)
    for index, item in enumerate(clean):
        if is_catchall(item):
            position = index
            break
    route["rules"] = clean[:position] + rules + clean[position:]


def load_config(path):
    try:
        with open(path, "r", encoding="utf-8-sig") as handle:
            data = json.load(handle)
    except FileNotFoundError:
        print("ERROR=找不到配置文件 %s" % path)
        raise SystemExit(2)
    except json.JSONDecodeError as exc:
        print("ERROR=配置文件不是合法 JSON：%s" % exc)
        raise SystemExit(2)
    if not isinstance(data, dict):
        print("ERROR=配置文件根节点必须是对象")
        raise SystemExit(2)
    return data


def pick_resolver(config):
    """从现有 dns.servers 里选一个真实存在的 tag 供域名出站使用。

    优先 local 类型（系统解析），否则取第一个带 tag 的 server；都没有则返回 None。
    """
    dns = config.get("dns")
    if not isinstance(dns, dict):
        return None
    servers = dns.get("servers")
    if not isinstance(servers, list):
        return None
    first_tag = None
    for server in servers:
        if not isinstance(server, dict):
            continue
        tag = server.get("tag")
        if not tag:
            continue
        if first_tag is None:
            first_tag = tag
        if server.get("type") == "local" or server.get("address") == "local":
            return tag
    return first_tag


def write_config(config, path):
    text = json.dumps(config, ensure_ascii=False, indent=2) + "\n"
    with open(path, "w", encoding="utf-8", newline="\n") as handle:
        handle.write(text)


def cmd_apply(args):
    global RESOLVER_TAG
    if not args.input or not args.output:
        print("ERROR=apply 需要 --input 和 --output")
        return 2
    config = load_config(args.file)
    RESOLVER_TAG = pick_resolver(config)
    with open(args.input, "r", encoding="utf-8-sig", errors="replace") as handle:
        lines = handle.read().splitlines()
    items, skipped, errors = collect(lines)
    picked = pick(items, args.pick, args.per_scheme)
    if not picked:
        print("ERROR=没有解析到可用代理")
        return 1
    outbounds, rules = derive(picked)
    cleaned, dropped = [], []
    for outbound in outbounds:
        clean, sub = sanitize(outbound)
        cleaned.append(clean)
        dropped.extend(sub)
    merge(config, cleaned, rules)
    write_config(config, args.output)

    counts = Counter(item["outbound"]["type"] for item in picked)
    print("PICKED=%d" % len(picked))
    print("BY_TYPE=" + ",".join("%s:%d" % pair for pair in sorted(counts.items())))
    if skipped:
        print("SKIPPED=" + ",".join("%s:%d" % pair for pair in sorted(skipped.items())))
        print("NOTE=跳过 %d 条不支持的协议（写进配置会让 V2bX 起不来）：%s"
              % (sum(skipped.values()),
                 "、".join("%s(%s)" % (key, SKIP_REASONS.get(key, "无法识别"))
                           for key in sorted(skipped))))
    if errors:
        print("NOTE=另有 %d 条链接凭据不全或格式错误，已跳过" % sum(errors.values()))
    print("UDP_GROUP=%d" % (1 if any(outbound.get("tag") == UDP_TAG
                                     for outbound in cleaned) else 0))
    if dropped:
        print("WARN=%d 个未知字段已丢弃：%s" % (len(dropped), ",".join(sorted(set(dropped)))))
    return 0


def cmd_revert(args):
    if not args.output:
        print("ERROR=revert 需要 --output")
        return 2
    config = load_config(args.file)
    merge(config, [], [])
    write_config(config, args.output)
    print("REVERTED=1")
    return 0


def cmd_status(args):
    config = load_config(args.file)
    outbounds = [item for item in config.get("outbounds") or [] if is_chain_outbound(item)]
    route = config.get("route")
    rules = []
    if isinstance(route, dict):
        rules = [item for item in route.get("rules") or [] if is_chain_rule(item)]
    nodes = [item for item in outbounds if item.get("type") != "urltest"]
    groups = [item for item in outbounds if item.get("type") == "urltest"]
    print("NODES=%d" % len(nodes))
    print("GROUPS=%d" % len(groups))
    print("RULES=%d" % len(rules))
    print("INJECTED=%d" % (1 if nodes and rules else 0))
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser()
    parser.add_argument("action", choices=("apply", "revert", "status"))
    parser.add_argument("--file", required=True)
    parser.add_argument("--output")
    parser.add_argument("--input")
    parser.add_argument("--pick", type=int, default=90)
    parser.add_argument("--per-scheme", type=int, default=10, dest="per_scheme")
    args = parser.parse_args(argv)
    if args.action == "apply":
        return cmd_apply(args)
    if args.action == "revert":
        return cmd_revert(args)
    return cmd_status(args)


if __name__ == "__main__":
    sys.exit(main())
CHAIN_PY_EOF
    chmod 700 "$CHAIN_PY"
    if ! python3 -c 'import ast,sys; ast.parse(open(sys.argv[1], encoding="utf-8").read())' "$CHAIN_PY" >/dev/null 2>&1; then
        if [[ -n "$prev" && -f "$prev" ]]; then
            mv -f "$prev" "$CHAIN_PY"
            chmod 700 "$CHAIN_PY"
            echo -e "${yellow}新解析器语法自检未通过，已保留上一版${plain}"
        else
            rm -f "$CHAIN_PY"
            echo -e "${red}解析器语法自检未通过，且没有上一版可回退${plain}"
            return 1
        fi
    fi
    [[ -n "$prev" ]] && rm -f "$prev"
    return 0
}

chain_trim_log() {
    [[ -f "$CHAIN_LOG" ]] || return 0
    local size
    size=$(wc -c < "$CHAIN_LOG" 2>/dev/null || echo 0)
    if [[ "${size:-0}" -gt 262144 ]]; then
        tail -n 200 "$CHAIN_LOG" > "$CHAIN_LOG.tmp" 2>/dev/null && mv -f "$CHAIN_LOG.tmp" "$CHAIN_LOG"
    fi
}

chain_lock() {
    if [[ -d "$CHAIN_LOCK" ]]; then
        if find "$CHAIN_LOCK" -maxdepth 0 -mmin +30 2>/dev/null | grep -q .; then
            rm -rf "$CHAIN_LOCK"
        else
            return 1
        fi
    fi
    mkdir "$CHAIN_LOCK" 2>/dev/null
}

chain_unlock() {
    rm -rf "$CHAIN_LOCK"
}

chain_ensure_cron_tool() {
    command -v crontab >/dev/null 2>&1 && return 0
    case "${release}" in
        alpine) apk add --no-cache busybox >/dev/null 2>&1 ;;
        centos) yum install -y cronie >/dev/null 2>&1 ;;
        arch) pacman -S --noconfirm --needed cronie >/dev/null 2>&1 ;;
        *) apt-get update -y >/dev/null 2>&1; apt-get install -y cron >/dev/null 2>&1 ;;
    esac
    command -v crontab >/dev/null 2>&1
}

chain_cron_service() {
    if [[ x"${release}" == x"alpine" ]]; then
        rc-update add crond default >/dev/null 2>&1
        rc-service crond start >/dev/null 2>&1
        local pid
        pid=$(pgrep -x crond 2>/dev/null | head -n1)
        [[ -n "$pid" ]] && kill -HUP "$pid" 2>/dev/null
    else
        local unit="cron"
        [[ x"${release}" == x"centos" ]] && unit="crond"
        systemctl enable "$unit" >/dev/null 2>&1
        systemctl start "$unit" >/dev/null 2>&1
    fi
    return 0
}

chain_cron_install() {
    local cron_expr="$1" line tmp
    [[ -z "$cron_expr" ]] && cron_expr="0 */6 * * *"
    chain_ensure_cron_tool || return 1
    line="$cron_expr /usr/bin/V2bX chain-sync >> $CHAIN_LOG 2>&1 # $CHAIN_CRON_TAG"
    tmp=$(mktemp)
    crontab -l 2>/dev/null | grep -v "$CHAIN_CRON_TAG" > "$tmp"
    printf '%s\n' "$line" >> "$tmp"
    if crontab "$tmp" >/dev/null 2>&1; then
        rm -f "$tmp"
        chain_cron_service
        return 0
    fi
    rm -f "$tmp"
    return 1
}

chain_cron_remove() {
    command -v crontab >/dev/null 2>&1 || return 0
    local tmp
    tmp=$(mktemp)
    crontab -l 2>/dev/null | grep -v "$CHAIN_CRON_TAG" > "$tmp"
    crontab "$tmp" >/dev/null 2>&1
    rm -f "$tmp"
    return 0
}

chain_restart_verify() {
    local state
    check_status
    state=$?
    (( state == 2 )) && return 2
    (( state == 1 )) && return 0
    : > "$CHAIN_ORIGIN.restartlog"
    restart 1 >>"$CHAIN_ORIGIN.restartlog" 2>&1
    # 全协议出站启动更慢，给三轮复查机会，避免误判失败触发回滚
    for wait in 3 6 10; do
        sleep "$wait"
        if check_status; then
            rm -f "$CHAIN_ORIGIN.restartlog"
            return 0
        fi
    done
    if command -v journalctl >/dev/null 2>&1; then
        journalctl -u V2bX.service -n 25 --no-pager >>"$CHAIN_ORIGIN.restartlog" 2>&1
    fi
    return 1
}

chain_commit() {
    local newfile="$1"
    if cmp -s "$newfile" "$CHAIN_ORIGIN"; then
        rm -f "$newfile"
        echo "配置无变化，跳过重启"
        return 0
    fi
    cp -p "$CHAIN_ORIGIN" "$CHAIN_ORIGIN.chainbak" 2>/dev/null
    chmod 644 "$newfile" 2>/dev/null
    mv -f "$newfile" "$CHAIN_ORIGIN"
    if chain_restart_verify; then
        echo -e "${green}已写入 $CHAIN_ORIGIN 并重启 V2bX${plain}"
        return 0
    fi
    cp -p "$CHAIN_ORIGIN" "$CHAIN_ORIGIN.chainfail" 2>/dev/null
    [[ -f "$CHAIN_ORIGIN.chainbak" ]] && mv -f "$CHAIN_ORIGIN.chainbak" "$CHAIN_ORIGIN"
    if [[ x"${release}" == x"alpine" ]]; then
        service V2bX restart >/dev/null 2>&1
    else
        systemctl restart V2bX >/dev/null 2>&1
    fi
    sleep 3
    if check_status; then
        echo -e "${red}V2bX 启动失败，已回滚上一份配置并恢复运行（现场见 $CHAIN_ORIGIN.chainfail）${plain}"
    else
        echo -e "${red}回滚后 V2bX 仍未启动，请执行 V2bX log 排查${plain}"
    fi
    if [[ -s "$CHAIN_ORIGIN.restartlog" ]]; then
        echo -e "${yellow}--- 启动失败时的实际报错 ---${plain}"
        tail -n 25 "$CHAIN_ORIGIN.restartlog"
        echo -e "${yellow}--- 报错结束 ---${plain}"
    fi
    chain_conf_set LAST_RESULT "重启失败已回滚"
    return 1
}

chain_sync() {
    ( chain_sync_run "$@" )
}

chain_sync_run() {
    trap 'chain_unlock' EXIT
    local force="$1" enabled url raw tmpout summary picked
    enabled=$(chain_conf_get ENABLED)
    if [[ "$enabled" != "1" && "$force" != "force" ]]; then
        echo "链式代理未开启，无需同步。"
        return 0
    fi
    chain_trim_log
    if ! chain_lock; then
        echo "上一次同步还没结束，本次跳过。"
        return 0
    fi
    if [[ ! -f "$CHAIN_ORIGIN" ]]; then
        echo -e "${red}未找到 $CHAIN_ORIGIN，请先用菜单 15 生成配置${plain}"
        chain_conf_set LAST_RESULT "缺少 sing_origin.json"
        return 1
    fi
    chain_ensure_python || return 1
    chain_write_py || return 1
    url=$(chain_conf_get URL)
    [[ -z "$url" ]] && url="$CHAIN_DEFAULT_URL"
    echo "拉取代理列表：$url"
    raw=$(mktemp)
    if ! curl -fsSL --max-time 30 --retry 2 -A "V2bX-chain/1.0" "$url" -o "$raw"; then
        echo -e "${red}下载失败，现有配置保持不变${plain}"
        rm -f "$raw"
        chain_conf_set LAST_RUN "$(date '+%F %T')"
        chain_conf_set LAST_RESULT "下载失败"
        return 1
    fi
    tmpout=$(mktemp)
    if ! summary=$(python3 "$CHAIN_PY" apply --input "$raw" --file "$CHAIN_ORIGIN" --output "$tmpout" --pick "$CHAIN_PICK" --per-scheme "$CHAIN_PER_SCHEME" 2>&1); then
        echo -e "${red}解析失败：${plain}$summary"
        rm -f "$raw" "$tmpout"
        chain_conf_set LAST_RUN "$(date '+%F %T')"
        chain_conf_set LAST_RESULT "解析失败"
        return 1
    fi
    rm -f "$raw"
    picked=$(printf '%s\n' "$summary" | sed -n 's/^PICKED=//p')
    if [[ -z "$picked" || "$picked" == "0" ]]; then
        echo -e "${red}列表里没有可用代理，现有配置保持不变${plain}"
        rm -f "$tmpout"
        chain_conf_set LAST_RUN "$(date '+%F %T')"
        chain_conf_set LAST_RESULT "无可用代理"
        return 1
    fi
    printf '%s\n' "$summary" | grep -v '^PICKED=' | sed 's/^/  /'
    chain_commit "$tmpout" || return 1
    chain_conf_set LAST_RUN "$(date '+%F %T')"
    chain_conf_set LAST_COUNT "$picked"
    chain_conf_set LAST_RESULT "成功"
    return 0
}

chain_show_summary() {
    local enabled url human last_run last_count last_result
    enabled=$(chain_conf_get ENABLED)
    enabled=${enabled:-0}
    url=$(chain_conf_get URL)
    [[ -z "$url" ]] && url="$CHAIN_DEFAULT_URL"
    human=$(chain_conf_get HUMAN)
    [[ -z "$human" ]] && human="每 6 小时"
    last_run=$(chain_conf_get LAST_RUN)
    last_count=$(chain_conf_get LAST_COUNT)
    last_result=$(chain_conf_get LAST_RESULT)
    if [[ "$enabled" == "1" ]]; then
        echo -e "  状态：${green}已开启${plain}"
    else
        echo -e "  状态：${yellow}未开启${plain}"
    fi
    echo "  定时：$human"
    if [[ -n "$last_run" ]]; then
        echo "  上次：$last_run ${last_result}（${last_count:-0} 个出口）"
    fi
    echo "  源：$url"
    if [[ -f "$CHAIN_ORIGIN" ]]; then
        if grep -q '"chain-auto"' "$CHAIN_ORIGIN" 2>/dev/null; then
            echo -e "  已注入：${green}是${plain}"
        else
            echo -e "  已注入：${red}否${plain}"
        fi
    fi
}

chain_set_url() {
    local url
    read -rp "请输入代理列表地址（回车保留当前）：" url
    [[ -z "$url" ]] && return 0
    if [[ ! "$url" =~ ^https?:// ]]; then
        echo -e "${red}地址必须以 http:// 或 https:// 开头${plain}"
        return 1
    fi
    chain_conf_set URL "$url"
    echo -e "${green}已保存，建议用 4 立即同步一次验证${plain}"
}

chain_set_cron() {
    local choice cron human
    echo "  1. 每 30 分钟"
    echo "  2. 每 1 小时"
    echo "  3. 每 3 小时"
    echo "  4. 每 6 小时（默认）"
    echo "  5. 每 12 小时"
    echo "  6. 每天凌晨 4:17"
    read -rp "请输入选择 [1-6]: " choice
    case "$choice" in
        1) cron="*/30 * * * *"; human="每 30 分钟" ;;
        2) cron="0 * * * *"; human="每 1 小时" ;;
        3) cron="0 */3 * * *"; human="每 3 小时" ;;
        4) cron="0 */6 * * *"; human="每 6 小时" ;;
        5) cron="0 */12 * * *"; human="每 12 小时" ;;
        6) cron="17 4 * * *"; human="每天 04:17" ;;
        *) echo -e "${red}请输入正确的数字 [1-6]${plain}"; return 1 ;;
    esac
    chain_conf_set CRON "$cron"
    chain_conf_set HUMAN "$human"
    if [[ "$(chain_conf_get ENABLED)" == "1" ]]; then
        if chain_cron_install "$cron"; then
            echo -e "${green}定时已更新为 $human${plain}"
        else
            echo -e "${red}定时已保存，但 crontab 写入失败${plain}"
        fi
    else
        echo -e "${green}定时已保存为 $human（开启后生效）${plain}"
    fi
}

chain_show_log() {
    if [[ -f "$CHAIN_LOG" ]]; then
        tail -n 30 "$CHAIN_LOG"
    else
        echo "还没有同步日志"
    fi
}

chain_enable() {
    check_install || return 1
    if [[ ! -f "$CHAIN_ORIGIN" ]]; then
        echo -e "${red}未找到 /etc/V2bX/sing_origin.json，请先用菜单 15 生成配置${plain}"
        return 1
    fi
    if ! grep -q '"sing"' /etc/V2bX/config.json 2>/dev/null; then
        echo -e "${yellow}提示：config.json 里没有 sing 核，链式代理不会生效${plain}"
    fi
    chain_ensure_python || return 1
    [[ -z "$(chain_conf_get URL)" ]] && chain_conf_set URL "$CHAIN_DEFAULT_URL"
    if [[ -z "$(chain_conf_get CRON)" ]]; then
        chain_conf_set CRON "0 */6 * * *"
        chain_conf_set HUMAN "每 6 小时"
    fi
    chain_write_py || return 1
    echo "开始首次同步 ..."
    if ! chain_sync force; then
        echo -e "${red}首次同步失败，未开启链式代理${plain}"
        return 1
    fi
    chain_conf_set ENABLED 1
    if chain_cron_install "$(chain_conf_get CRON)"; then
        echo -e "${green}链式代理已开启，定时任务已写入 crontab${plain}"
    else
        echo -e "${yellow}链式代理已开启，但 crontab 写入失败，请检查 cron 是否正常运行${plain}"
    fi
    return 0
}

chain_disable() {
    chain_cron_remove
    if [[ ! -f "$CHAIN_ORIGIN" ]]; then
        chain_conf_set ENABLED 0
        echo -e "${green}已关闭（没有 sing_origin.json，无需恢复）${plain}"
        return 0
    fi
    chain_ensure_python || return 1
    chain_write_py || return 1
    local tmp
    tmp=$(mktemp)
    if ! python3 "$CHAIN_PY" revert --file "$CHAIN_ORIGIN" --output "$tmp"; then
        rm -f "$tmp"
        echo -e "${red}恢复配置失败，请手工检查 $CHAIN_ORIGIN${plain}"
        return 1
    fi
    if chain_commit "$tmp"; then
        chain_conf_set ENABLED 0
        chain_conf_set LAST_RESULT "已关闭"
        echo -e "${green}链式代理已关闭，已恢复直连${plain}"
        return 0
    fi
    echo -e "${red}恢复失败，配置未改动（仍为链式），定时任务已移除，可稍后重试关闭${plain}"
    return 1
}

chain_toggle() {
    local enabled
    enabled=$(chain_conf_get ENABLED)
    enabled=${enabled:-0}
    if [[ "$enabled" == "1" ]]; then
        confirm "确定关闭链式代理并恢复直连吗" "y" || return 0
        chain_disable
        return 0
    fi
    echo -e "${red}注意：开启后本机 sing 核所有节点的出站流量都会经由第三方免费代理转发，${plain}"
    echo -e "${red}代理方可以看到明文流量、注入内容或记录访问，只建议自用或测试环境使用。${plain}"
    confirm "确认开启" "n" || return 0
    chain_enable
}

chain_menu() {
    local choice temp_key
    while true; do
        echo ""
        echo -e "${green}singbox 链式代理${plain}"
        chain_show_summary
        echo "————————————————"
        echo "  1. 开启 / 关闭"
        echo "  2. 设置定时"
        echo "  3. 设置代理列表地址"
        echo "  4. 立即同步一次"
        echo "  5. 查看最近日志"
        echo "  0. 返回主菜单"
        read -rp "请输入选择 [0-5]: " choice
        case "$choice" in
            1) chain_toggle ;;
            2) chain_set_cron ;;
            3) chain_set_url ;;
            4) chain_sync force; echo ""; read -rp "按回车继续: " temp_key ;;
            5) chain_show_log; echo ""; read -rp "按回车继续: " temp_key ;;
            0) before_show_menu; return 0 ;;
            *) echo -e "${red}请输入正确的数字 [0-5]${plain}" ;;
        esac
    done
}

show_usage() {
    echo "V2bX 管理脚本使用方法: "
    echo "------------------------------------------"
    echo "V2bX              - 显示管理菜单 (功能更多)"
    echo "V2bX start        - 启动 V2bX"
    echo "V2bX stop         - 停止 V2bX"
    echo "V2bX restart      - 重启 V2bX"
    echo "V2bX status       - 查看 V2bX 状态"
    echo "V2bX enable       - 设置 V2bX 开机自启"
    echo "V2bX disable      - 取消 V2bX 开机自启"
    echo "V2bX log          - 查看 V2bX 日志"
    echo "V2bX x25519       - 生成 x25519 密钥"
    echo "V2bX generate     - 生成 V2bX 配置文件"
    echo "V2bX chain        - singbox 链式代理（开关/定时/列表源）"
    echo "V2bX chain-sync   - 立即同步一次链式代理（供 cron 调用）"
    echo "V2bX update       - 更新 V2bX"
    echo "V2bX update x.x.x - 安装 V2bX 指定版本"
    echo "V2bX install      - 安装 V2bX"
    echo "V2bX uninstall    - 卸载 V2bX"
    echo "V2bX version      - 查看 V2bX 版本"
    echo "------------------------------------------"
}

show_menu() {
    echo -e "
  ${green}V2bX 后端管理脚本，${plain}${red}不适用于docker${plain}
--- https://github.com/w243420707/v2bx_rev ---
  ${green}0.${plain} 修改配置
————————————————
  ${green}1.${plain} 安装 V2bX
  ${green}2.${plain} 更新 V2bX
  ${green}3.${plain} 卸载 V2bX
————————————————
  ${green}4.${plain} 启动 V2bX
  ${green}5.${plain} 停止 V2bX
  ${green}6.${plain} 重启 V2bX
  ${green}7.${plain} 查看 V2bX 状态
  ${green}8.${plain} 查看 V2bX 日志
————————————————
  ${green}9.${plain} 设置 V2bX 开机自启
  ${green}10.${plain} 取消 V2bX 开机自启
————————————————
  ${green}11.${plain} 一键安装 bbr (最新内核)
  ${green}12.${plain} 查看 V2bX 版本
  ${green}13.${plain} 生成 X25519 密钥
  ${green}14.${plain} 升级 V2bX 维护脚本
  ${green}15.${plain} 生成 V2bX 配置文件
  ${green}16.${plain} 放行 VPS 的所有网络端口
  ${green}17.${plain} singbox 链式代理
  ${green}18.${plain} 退出脚本
 "
 #后续更新可加入上方字符串中
    show_status
    echo && read -rp "请输入选择 [0-18]: " num

    case "${num}" in
        0) config ;;
        1) check_uninstall && install ;;
        2) check_install && update ;;
        3) check_install && uninstall ;;
        4) check_install && start ;;
        5) check_install && stop ;;
        6) check_install && restart ;;
        7) check_install && status ;;
        8) check_install && show_log ;;
        9) check_install && enable ;;
        10) check_install && disable ;;
        11) install_bbr ;;
        12) check_install && show_V2bX_version ;;
        13) check_install && generate_x25519_key ;;
        14) update_shell ;;
        15) generate_config_file ;;
        16) open_ports ;;
        17) check_install && chain_menu ;;
        18) exit ;;
        *) echo -e "${red}请输入正确的数字 [0-18]${plain}" ;;
    esac
}


if [[ $# > 0 ]]; then
    case $1 in
        "start") check_install 0 && start 0 ;;
        "stop") check_install 0 && stop 0 ;;
        "restart") check_install 0 && restart 0 ;;
        "status") check_install 0 && status 0 ;;
        "enable") check_install 0 && enable 0 ;;
        "disable") check_install 0 && disable 0 ;;
        "log") check_install 0 && show_log 0 ;;
        "update") check_install 0 && update 0 $2 ;;
        "config") config $* ;;
        "generate") generate_config_file ;;
        "install") check_uninstall 0 && install 0 ;;
        "uninstall") check_install 0 && uninstall 0 ;;
        "x25519") check_install 0 && generate_x25519_key 0 ;;
        "version") check_install 0 && show_V2bX_version 0 ;;
        "chain") check_install 0 && chain_menu ;;
        "chain-sync") chain_sync; exit $? ;;
        "update_shell") update_shell ;;
        *) show_usage
    esac
else
    show_menu
fi
