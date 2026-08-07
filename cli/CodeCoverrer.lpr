(******************************************************************************)
(* CodeCoverrer                                                    01.08.2026 *)
(*                                                                            *)
(* Version     : 0.01                                                         *)
(*                                                                            *)
(* Author      : Uwe Schächterle (Corpsman)                                   *)
(*                                                                            *)
(* Support     : www.Corpsman.de                                              *)
(*                                                                            *)
(* Description : Application to utilize usercode for codecoverage measuring.  *)
(*                                                                            *)
(* License     : See the file license.md, located under:                      *)
(*  https://github.com/PascalCorpsman/Software_Licenses/blob/main/license.md  *)
(*  for details about the license.                                            *)
(*                                                                            *)
(*               It is not allowed to change or remove this text from any     *)
(*               source file of the project.                                  *)
(*                                                                            *)
(* Warranty    : There is no warranty, neither in correctness of the          *)
(*               implementation, nor anything other that could happen         *)
(*               or go wrong, use at your own risk.                           *)
(*                                                                            *)
(* Known Issues: none                                                         *)
(*                                                                            *)
(* History     : 0.01 - Initial version                                       *)
(*                                                                            *)
(******************************************************************************)
Program CodeCoverrer;

{$MODE objfpc}{$H+}

Uses
  SysUtils, ucodecoverer;

{$R *.res}

Procedure PrintUsage;
Begin
  WriteLn('Usage: CodeCoverrer <project.lpi> <add|del> [rulefile] [unittestproject]');
  WriteLn('  add : add coverage measurement');
  WriteLn('  del : delete coverage measurement');
  WriteLn('  unittestproject : if set, add InitProject/FinalizeProject in test units with RegisterTest in initialization');
End;

Function ParseAction(Const ARawAction: String; Out AAction: TCoverageAction): Boolean;
Var
  LAction: String;
Begin
  LAction := LowerCase(Trim(ARawAction));
  Result := True;

  If LAction = 'add' Then
    AAction := caAddMeasurement
  Else If (LAction = 'del') Or (LAction = 'delete') Or (LAction = 'dell') Then
    AAction := caDeleteMeasurement
  Else
    Result := False;
End;

Var
  Coverer: TCodeCoverer;
  ProjectFile: String;
  RuleFile: String;
  UnitTestProject: Boolean;
  ExtraParam: String;
  i: Integer;
  Action: TCoverageAction;
Begin
  If ParamCount < 2 Then Begin
    PrintUsage;
    Halt(1);
  End;

  ProjectFile := ParamStr(1);
  If Not SameText(ExtractFileExt(ProjectFile), '.lpi') Then Begin
    WriteLn('Error: first parameter must be a .lpi file.');
    PrintUsage;
    Halt(2);
  End;

  If Not FileExists(ProjectFile) Then Begin
    WriteLn('Error: project file not found: ', ProjectFile);
    Halt(3);
  End;

  If Not ParseAction(ParamStr(2), Action) Then Begin
    WriteLn('Error: unknown action parameter: ', ParamStr(2));
    PrintUsage;
    Halt(4);
  End;

  RuleFile := '';
  UnitTestProject := False;

  For i := 3 To ParamCount Do Begin
    ExtraParam := Trim(ParamStr(i));
    If SameText(ExtraParam, 'unittestproject') Then
      UnitTestProject := True
    Else If RuleFile = '' Then
      RuleFile := ExtraParam
    Else Begin
      WriteLn('Error: unknown extra parameter: ', ExtraParam);
      PrintUsage;
      Halt(5);
    End;
  End;

  If (RuleFile <> '') And (Not FileExists(RuleFile)) Then Begin
    WriteLn('Error: rule file not found: ', RuleFile);
    Halt(6);
  End;

  Coverer := TCodeCoverer.Create;
  Try
    If Not Coverer.Execute(ProjectFile, Action, RuleFile, UnitTestProject) Then
      Halt(7);
  Finally
    Coverer.Free;
  End;

End.

