# RPM spec for {{PROJECT_NAME}}; built by packaging/rpm/build.sh.
# The version comes from the manifest, through `make package-rpm`.

Name:           {{PROJECT_DIST}}
Version:        %{version_from_make}
Release:        1%{?dist}
Summary:        {{PROJECT_DESC}}
License:        {{LICENSE_ID}}
URL:            https://github.com/{{GITHUB_OWNER}}/{{PROJECT_SLUG}}
# TODO(template): noarch for Python, Node or scripts; remove it for compiled code.
BuildArch:      noarch
# TODO(template): what the program needs at run time, e.g. python3 >= {{MIN_LANG_VERSION}}.
Requires:       TODO(template)

%description
{{PROJECT_DESC}}

%install
# TODO(template): install the program into %{buildroot} from the artifacts in
# %{_sourcedir} (the project's dist/): for Python, the wheel's files under
# %{python3_sitelib}; for Node, the npm tarball under %{_prefix}/lib/node_modules.
install -Dm644 %{_sourcedir}/../README.md %{buildroot}%{_docdir}/%{name}/README.md

%files
%doc %{_docdir}/%{name}/README.md
# TODO(template): list every installed file or directory.
