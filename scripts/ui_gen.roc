#!/usr/bin/env roc-stable
app [main!] {
	cli: platform "https://github.com/roc-lang/basic-cli/releases/download/0.28.1/7brgwR8YUqfeGrkdfF1V4GPPN7DnP7ftqub9KcrTEZtr.tar.zst",
	roc: "0.1.0",
}

import cli.OsStr
import cli.Path
import cli.Stderr
import cli.Stdout
import src/UiCatalog

## Check declaration parity between `platform/SignalsUi.roc` and `platform/TeaUi.roc`.
##
##     roc run scripts/ui_gen.roc -- --check
main! : List(OsStr) => Try({}, _)
main! = |raw_args| {
	args = raw_args.map(OsStr.display).drop_if(|arg| arg == "--")
	match args {
		["--check"] => check_parity!({})
		_ => {
			Stderr.line!("Use `ui_gen.roc -- --check`.")?
			Err(Exit(1))
		}
	}
}

check_parity! : {} => Try({}, _)
check_parity! = |{}| {
	signals_source = Path.read_utf8!(Path.utf8("platform/SignalsUi.roc"))?
	tea_source = Path.read_utf8!(Path.utf8("platform/TeaUi.roc"))?
	report = match UiCatalog.check_parity(signals_source, tea_source) {
		Ok(found) => found
		Err(NoBlock(name)) => {
			Stderr.line!("Ui parity check failed: missing `${name} := [].{` block.")?
			return Err(Exit(1))
		}
	}
	Stdout.line!(UiCatalog.format_report(report))?
	if UiCatalog.is_ok(report) {
		Ok({})
	} else {
		Err(Exit(1))
	}
}
