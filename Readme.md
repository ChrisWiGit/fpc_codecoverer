# FPC CodeCoverer

There are multiple reasons to measure how much code was executed during a specific application run; the most important one is unit testing. As I was not able to find an application for measuring code coverage, I gave it a try and implemented this one.

> ! Attention ! <br>
> This project is in a prototype state, which means that large parts of the codebase are currently "vibe coded" in order to test the principles and feasibility. The plan is to rework the complete codebase after its usefulness has been proven.


Unit test fails due to not cover 100% of methods:
![](doc/unittest_fail.png)

Unit Test pass when all dut methods are called:
![](doc/unittest_pass.png)

To measure code coverage, you need multiple steps:

1. automatically instrument the codebase to be measured with special measuring code
2. run the code that needs to be measured and record data
3. analyze the measured data
4. repeat steps 1-3 until goals are reached

This repository holds everything needed to fulfill these steps.

## The CLI tool

The [cli](cli) tool is used to automatically add / remove the measuring code to codebase.