#!/bin/bash
cd /sda5/sda5/Tools/Projects/FPC_Understand/CodeCoverer/Visualizer/
lazbuild -B CCV_Visualizer.lpi

if [[ ! -f CCV_Visualizer ]]; then
	echo "Error: CCV_Visualizer was not created."
	exit 1
fi

./CCV_Visualizer /sda5/sda5/Tools/Projects/FPC_Understand/CodeCoverer/Demo_Project1/project1.ccv

