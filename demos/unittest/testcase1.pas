Unit TestCase1;

{$MODE objfpc}{$H+}

Interface

Uses
 Classes, SysUtils, fpcunit, testregistry, udut;

Type

  { TTestCase1 }

  TTestCase1 = Class(TTestCase)
  private
    fdut: TDut;
  protected
    Procedure SetUp; override;
    Procedure TearDown; override;
  published
    Procedure Test1;
    Procedure Test2;
    Procedure Test3;
    Procedure CoverTest;
  End;

Implementation

Procedure TTestCase1.Test1;
Begin
  AssertEquals(fdut.Method1, 42);
End;

Procedure TTestCase1.Test2;
Begin
  AssertEquals(fdut.Method2(41), 42);
End;

Procedure TTestCase1.Test3;
Begin
  (*
   * This Test is deactivated on purpose to show how the ucoverer let the
   * testsystem fail, if the line is commented in, all tests pass ;)
   *)
  // AssertEquals(fdut.Method3(20, 22), 42);
End;

Procedure TTestCase1.CoverTest;
Var
  Coverage: Single;
  s: String;
Begin

  (*
   * This is a special test, as it utilices the ucoverer to directly detect if
   * the testcoverage was reached.
   *)
  Coverage := GetLiveCoverage;
  s := format('Expect coverage to be 100%, but is only %d', [round(Coverage * 100)]);
  AssertTrue(s, Coverage >= 0.99);

End;

Procedure TTestCase1.SetUp;
Begin
  fdut := TDut.Create;
End;

Procedure TTestCase1.TearDown;
Begin
  fdut.free;
End;

Initialization

  RegisterTest(TTestCase1);

Finalization

End.

