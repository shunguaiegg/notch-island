#!/usr/bin/perl
# 本文件是 ungive/mediaremote-adapter 中 bin/mediaremote-adapter.pl 的最小本地改写：
# BSD 3-Clause，Copyright (c) 2025 Jonas van den Berg，完整许可见
# ThirdParty/MediaRemoteAdapter.LICENSE。仅允许调用下方列出的 adapter_* 符号。
use strict;
use warnings;
use DynaLoader;

my $lib = shift @ARGV or die "Usage: mediaremote-mini.pl <dylib> [symbol]\n";
my $symbol = shift @ARGV // 'adapter_get_env';

# 显式符号白名单：dylib 来自第三方供应链，只暴露应用真正需要的入口。
my %ALLOWED = map { $_ => 1 } qw(
  adapter_get     adapter_get_env
  adapter_send    adapter_send_env
  adapter_seek    adapter_seek_env
  adapter_repeat  adapter_repeat_env
  adapter_shuffle adapter_shuffle_env
  adapter_speed   adapter_speed_env
  adapter_stream  adapter_stream_env
);
$ALLOWED{$symbol} or die "Invalid function name\n";

my $handle = DynaLoader::dl_load_file($lib, 0)
  or die "Failed to load dylib: " . DynaLoader::dl_error() . "\n";
# dylib 的构造函数会安装 SIGTERM 处理器且不退出进程；恢复默认处置，
# 确保调用方（应用）的终止信号能真正结束本进程。
$SIG{TERM} = 'DEFAULT';
my $sym = DynaLoader::dl_find_symbol($handle, $symbol)
  or die "Failed to find symbol '$symbol'\n";
my $func = DynaLoader::dl_install_xsub("main::$symbol", $sym);
&$func();
