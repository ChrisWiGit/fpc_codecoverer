# FPC CodeCoverer

There are multiple reasons to measure how much code was executed during a specific application run; the most important one is unit testing. As I was not able to find an application for measuring code coverage, I gave it a try and implemented this one.

> ! Attention ! <br>
> This project is in a prototype state, which means that large parts of the codebase are currently "vibe coded" to test the principles and feasibility. The plan is to rework the complete codebase after its usefulness has been proven.


Unit tests fail if not 100% of the methods are covered:
![](doc/unittest_fail.png)

Unit tests pass when all DUT methods are called:
![](doc/unittest_pass.png)

To measure code coverage, you need multiple steps:

1. automatically instrument the codebase to be measured with special measuring code
2. run the code that needs to be measured and record data
3. analyze the measured data
4. repeat steps 1-3 until goals are reached

This repository contains everything needed to fulfill these steps.

## Folders in this repository

| Folder | content |
| --- | --- |
| [cli](cli) | tool used to automatically add or remove the measuring code from the codebase |
| [demos](demos) | demos that show integration and usage |
| [doc](doc) | folder for storing documentation images |
| [lib](lib) | library that is included in the application to measure during runtime |
| [visualizer](visualizer) | application to visualize a recorded trace |