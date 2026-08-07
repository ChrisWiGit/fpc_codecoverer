#!/bin/bash
cd /sda5/sda5/Tools/Projects/FPC_Understand/CodeCoverer/
lazbuild -B CodeCoverrer.lpi

if [[ ! -f CodeCoverrer ]]; then
	echo "Error: CodeCoverrer was not created."
	exit 1
fi

./CodeCoverrer Demo_TestProject/fpcunitproject1.lpi del unittestproject

