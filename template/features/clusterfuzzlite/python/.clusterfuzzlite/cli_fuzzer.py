"""Coverage-guided fuzz target: the command line parser.

Same contract as fuzzing/fuzz_target.py: bad input is rejected, never a crash.
"""

import contextlib
import io
import sys

import atheris

with atheris.instrument_imports():
    from {{PROJECT_PKG}}.cli import build_parser


def test_one_input(data: bytes) -> None:
    provider = atheris.FuzzedDataProvider(data)
    arguments = [provider.ConsumeUnicodeNoSurrogates(64) for _ in range(provider.ConsumeIntInRange(0, 4))]
    # argparse prints its usage and exits on bad input; that is its contract.
    with (
        contextlib.suppress(SystemExit),
        contextlib.redirect_stderr(io.StringIO()),
        contextlib.redirect_stdout(io.StringIO()),
    ):
        build_parser().parse_args(arguments)


# TODO(template): add one <name>_fuzzer.py per parser reachable from untrusted input.

if __name__ == "__main__":
    atheris.Setup(sys.argv, test_one_input)
    atheris.Fuzz()
