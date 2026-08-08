(******************************************************************************)
(*                                                                            *)
(* Author      : Uwe Schächterle (Corpsman)                                   *)
(*                                                                            *)
(* This file is part of CodeCoverrer                                          *)
(*                                                                            *)
(*  See the file license.md, located under:                                   *)
(*  https://github.com/PascalCorpsman/Software_Licenses/blob/main/license.md  *)
(*  for details about the license.                                            *)
(*                                                                            *)
(*               It is not allowed to change or remove this text from any     *)
(*               source file of the project.                                  *)
(*                                                                            *)
(******************************************************************************)
Unit ucodecoverer;

{$MODE objfpc}{$H+}

Interface

Uses
  Classes, SysUtils, udomxml;

Type
  TCoverageAction = (caAddMeasurement, caDeleteMeasurement);

  TCodeCoverer = Class
  private
    Function ActiveProjectFiles(Const AProjectFile: String): TStringList;
    Function ValidateFilesToProcess(AFilesToProcess: TStringList): Boolean;
    Function AddCoverageMeasurement(Const AProjectFile: String;
      Const AFilesToProcess: TStringList; AUnitTestProject: Boolean): Boolean;
    Function DelCoverageMeasurement(Const AFilesToProcess: TStringList;
      AUnitTestProject: Boolean): Boolean;
  public
    Function Execute(Const AProjectFile: String; AAction: TCoverageAction;
      Const ARuleFile: String; AUnitTestProject: Boolean = False): Boolean;
  End;

Implementation

Uses LazFileUtils, uprojectsettings;

Function TCodeCoverer.ActiveProjectFiles(Const AProjectFile: String): TStringList;
Var
  Parser: TDomXML;
  UnitNode: TDomNode;
  Siblings: TDomNode;
  FileNode: TDomNode;
  PartOfNode: TDomNode;
  VersionNode: TDomNode;
  ProjectPath: String;
  FileValue: String;
  ResolvedFileName: String;
  LpiVersion: Integer;
  IsPartOfProject: Boolean;

  Function NormalizePathDelims(Const APath: String): String;
  Begin
{$IFDEF Linux}
    Result := StringReplace(APath, '\', PathDelim, [rfReplaceAll]);
{$ELSE}
    Result := StringReplace(APath, '/', PathDelim, [rfReplaceAll]);
{$ENDIF}
  End;

  Function ResolveLpiFileName(Const ARelativeOrAbsolutePath, ABasePath: String): String;
  Var
    LPath: String;
  Begin
    LPath := NormalizePathDelims(ARelativeOrAbsolutePath);

    If ExtractFileDrive(LPath) <> '' Then
      Result := ExpandFileName(LPath)
    Else If (LPath <> '') And (LPath[1] = PathDelim) Then
      Result := ExpandFileName(LPath)
    Else
      Result := ExpandFileName(ABasePath + LPath);
  End;

  Function IsRelevantSourceFile(Const AFileName: String): Boolean;
  Var
    Ext: String;
  Begin
    Ext := LowerCase(ExtractFileExt(AFileName));
    Result := (Ext = '.pas') Or (Ext = '.lpr');
  End;
Begin
  Result := TStringList.Create;
  Parser := TDomXML.Create;
  Try
    If Not Parser.LoadFromFile(AProjectFile) Then
      Exit;

    VersionNode := Parser.DocumentElement.FindNode('Version', False);
    If (Not Assigned(VersionNode)) Or (VersionNode.AttributeCount = 0) Then
      Exit;

    LpiVersion := StrToIntDef(VersionNode.AttributeValue['Value'], -1);
    If LpiVersion = -1 Then
      Exit;

    UnitNode := Parser.DocumentElement.FindNode('units', False);
    If Not Assigned(UnitNode) Then
      Exit;

    ProjectPath := IncludeTrailingPathDelimiter(ExtractFileDir(AProjectFile));
    Siblings := UnitNode.FirstChild;
    While Assigned(Siblings) Do Begin
      FileNode := Siblings.FindNode('Filename', False);
      If Assigned(FileNode) Then Begin
        FileValue := FileNode.AttributeValue['Value'];
        ResolvedFileName := ResolveLpiFileName(FileValue, ProjectPath);
        If Not FileExists(ResolvedFileName) Then
          ResolvedFileName := IncludeTrailingPathDelimiter(ExtractFilePath(AProjectFile)) +
            ExtractFileName(ResolvedFileName);

        If IsRelevantSourceFile(ResolvedFileName) Then Begin
          IsPartOfProject := False;
          PartOfNode := Siblings.FindNode('IsPartOfProject', False);
          If Assigned(PartOfNode) Then Begin
            If LowerCase(PartOfNode.AttributeValue['Value']) = 'true' Then
              IsPartOfProject := True;
          End
          Else Begin
            // Ab lpi version 13 bedeutet fehlendes IsPartOfProject = true.
            If LpiVersion >= 13 Then
              IsPartOfProject := True;
          End;

          If IsPartOfProject Then Begin
            If Result.IndexOf(ResolvedFileName) = -1 Then
              Result.Add(ResolvedFileName);
          End;
        End;
      End;

      Siblings := UnitNode.NextSibling;
    End;
  Finally
    Parser.Free;
  End;
End;

Function TCodeCoverer.ValidateFilesToProcess(AFilesToProcess: TStringList): Boolean;
Var
  i: Integer;
Begin
  Result := False;

  If Not Assigned(AFilesToProcess) Then Begin
    WriteLn('Error: no file list given.');
    Exit;
  End;

  If AFilesToProcess.Count = 0 Then Begin
    WriteLn('Error: no active project files found.');
    Exit;
  End;

  For i := AFilesToProcess.Count - 1 Downto 0 Do Begin
    If Not FileExists(AFilesToProcess[i]) Then Begin
      WriteLn('Warning: source file not found: ', AFilesToProcess[i]);
      AFilesToProcess.Delete(i);
    End;
  End;

  If AFilesToProcess.Count = 0 Then Begin
    WriteLn('Error: no existing source files left after validation.');
    Exit;
  End;

  Result := True;
End;

Function TCodeCoverer.AddCoverageMeasurement(Const AProjectFile: String;
  Const AFilesToProcess: TStringList; AUnitTestProject: Boolean): Boolean;
Var
 j, i: Integer;
  ImplementationIndex: Integer;
  BeginIndex: Integer;
  RoutineEnd: Integer;
  PrevMeaningfulIndex: Integer;
  FoundCount: Integer;
  FileInsertCount: Integer;
  ExitCount: Integer;
  UsesTouchedCount: Integer;
  FileUsesTouched: Boolean;
  LprUsesTouched: Boolean;
  LprChanged: Boolean;
  RoutineAlreadyInstrumented: Boolean;
  EnterMethodLineIndex: Integer;
  RoutineIndent: Integer;
  aUnitName: String;
  RoutineName: String;
  QualifiedRoutineName: String;
  CurrentFile: String;
  SourceLines: TStringList;
  ProjectSettings: TProjectSettings;
  ProjectSettingsFile: String;

  Function EscapePascalString(Const AValue: String): String;
  Begin
    Result := StringReplace(AValue, '''', '''''', [rfReplaceAll]);
  End;

  Function CodeWithoutLineComment(Const ALine: String): String;
  Var
    CommentPos: Integer;
  Begin
    CommentPos := Pos('//', ALine);
    If CommentPos > 0 Then
      Result := Trim(Copy(ALine, 1, CommentPos - 1))
    Else
      Result := Trim(ALine);
  End;

  Function StartsWithKeyword(Const ALine, AKeyword: String): Boolean;
  Begin
    Result := Pos(AKeyword, LowerCase(TrimLeft(ALine))) = 1;
  End;

  Function IsRoutineStart(Const ALine: String; Out ARoutineName: String): Boolean;
  Var
    S: String;
    CutPos: Integer;
  Begin
    Result := False;
    ARoutineName := '';
    S := TrimLeft(ALine);

    If StartsWithKeyword(S, 'class procedure ') Then
      Delete(S, 1, Length('class procedure '))
    Else If StartsWithKeyword(S, 'class function ') Then
      Delete(S, 1, Length('class function '))
    Else If StartsWithKeyword(S, 'class constructor ') Then
      Delete(S, 1, Length('class constructor '))
    Else If StartsWithKeyword(S, 'class destructor ') Then
      Delete(S, 1, Length('class destructor '))
    Else If StartsWithKeyword(S, 'procedure ') Then
      Delete(S, 1, Length('procedure '))
    Else If StartsWithKeyword(S, 'function ') Then
      Delete(S, 1, Length('function '))
    Else If StartsWithKeyword(S, 'constructor ') Then
      Delete(S, 1, Length('constructor '))
    Else If StartsWithKeyword(S, 'destructor ') Then
      Delete(S, 1, Length('destructor '))
    Else
      Exit;

    CutPos := Pos('(', S);
    If (CutPos = 0) Or ((Pos(':', S) > 0) And (Pos(':', S) < CutPos)) Then
      CutPos := Pos(':', S);
    If (CutPos = 0) Or ((Pos(';', S) > 0) And (Pos(';', S) < CutPos)) Then
      CutPos := Pos(';', S);

    If CutPos > 0 Then
      S := Copy(S, 1, CutPos - 1);

    ARoutineName := Trim(S);
    Result := ARoutineName <> '';
  End;

  Function IsBeginLine(Const ALine: String): Boolean;
  Var
    S: String;
    p: Integer;
    NextPos: Integer;

    Function IsIdentChar(C: Char): Boolean;
    Begin
      Result := ((C >= 'a') And (C <= 'z')) Or ((C >= '0') And (C <= '9')) Or
        (C = '_');
    End;
  Begin
    S := LowerCase(CodeWithoutLineComment(ALine));
    Result := False;

    p := Pos('begin', S);
    While p > 0 Do Begin
      If ((p = 1) Or (Not IsIdentChar(S[p - 1]))) And
        ((p + Length('begin') > Length(S)) Or
        (Not IsIdentChar(S[p + Length('begin')]))) Then Begin
        Result := True;
        Exit;
      End;

      If p + 1 <= Length(S) Then Begin
        NextPos := Pos('begin', Copy(S, p + 1, Length(S)));
        If NextPos > 0 Then
          p := p + NextPos
        Else
          p := 0;
      End
      Else
        p := 0;
    End;
  End;

  Function IsCommentOnlyLine(Const ALine: String): Boolean;
  Var
    S: String;
  Begin
    S := Trim(ALine);
    Result := (Pos('//', S) = 1) Or (Pos('{', S) = 1) Or (Pos('(*', S) = 1) Or (S = '');
  End;

  Function LeadingWhitespaceCount(Const ALine: String): Integer;
  Var
    k: Integer;
  Begin
    Result := 0;
    For k := 1 To Length(ALine) Do Begin
      If (ALine[k] = ' ') Or (ALine[k] = #9) Then
        Inc(Result)
      Else
        Exit;
    End;
  End;

  Function IsEndLine(Const ALine: String): Boolean;
  Var
    S: String;
  Begin
    S := LowerCase(Trim(ALine));
    Result := (S = 'end;') Or (S = 'end');
  End;

  Function IsEndBlockStarter(Const ALine: String): Boolean;
  Var
    S: String;
  Begin
    S := LowerCase(Trim(CodeWithoutLineComment(ALine)));
    Result := (S = 'case') Or (Pos('case ', S) = 1) Or
      (S = 'try') Or (Pos('try ', S) = 1) Or
      (S = 'asm') Or (Pos('asm ', S) = 1);
  End;

  Function IndentFromLine(Const ALine: String): String; forward;

  Function FindImplementationLine(Const ALines: TStringList): Integer;
  Var
    k: Integer;
  Begin
    Result := -1;
    For k := 0 To ALines.Count - 1 Do Begin
      If LowerCase(Trim(ALines[k])) = 'implementation' Then Begin
        Result := k;
        Exit;
      End;
    End;
  End;

  Function EnsureImplementationUsesCoverer(ALines: TStringList;
    AImplementationIndex: Integer): Boolean;
  Var
    k: Integer;
    UsesStart: Integer;
    UsesEnd: Integer;
    SemiPos: Integer;
    ClauseText: String;
    LineText: String;
    PrefixText: String;
    SuffixText: String;
    T: String;
  Begin
    Result := False;
    UsesStart := -1;
    UsesEnd := -1;

    k := AImplementationIndex + 1;
    While k < ALines.Count Do Begin
      T := Trim(ALines[k]);
      If (T = '') Or (Pos('//', T) = 1) Or (Pos('{', T) = 1) Or (Pos('(*', T) = 1) Then Begin
        Inc(k);
        Continue;
      End;

      If Pos('uses', LowerCase(TrimLeft(ALines[k]))) = 1 Then
        UsesStart := k;
      Break;
    End;

    If UsesStart = -1 Then Begin
      ALines.Insert(AImplementationIndex + 1, 'uses ucoverer;');
      Result := True;
      Exit;
    End;

    ClauseText := '';
    For k := UsesStart To ALines.Count - 1 Do Begin
      ClauseText := ClauseText + ' ' + LowerCase(ALines[k]);
      If Pos(';', ALines[k]) > 0 Then Begin
        UsesEnd := k;
        Break;
      End;
    End;

    If Pos('ucoverer', ClauseText) > 0 Then
      Exit;

    If UsesEnd = -1 Then Begin
      ALines.Insert(UsesStart + 1, '  ucoverer;');
      Result := True;
      Exit;
    End;

    LineText := ALines[UsesEnd];
    SemiPos := LastDelimiter(';', LineText);
    If SemiPos = 0 Then Begin
      ALines.Insert(UsesEnd + 1, '  ucoverer;');
      Result := True;
      Exit;
    End;

    PrefixText := Copy(LineText, 1, SemiPos - 1);
    SuffixText := Copy(LineText, SemiPos, Length(LineText));
    ALines[UsesEnd] := PrefixText + ', ucoverer' + SuffixText;
    Result := True;
  End;

  Function EnsureProgramUsesCoverer(ALines: TStringList): Boolean;
  Var
    k: Integer;
    UsesStart: Integer;
    UsesEnd: Integer;
    SemiPos: Integer;
    ClauseText: String;
    LineText: String;
    PrefixText: String;
    SuffixText: String;
  Begin
    Result := False;
    UsesStart := -1;
    UsesEnd := -1;

    For k := 0 To ALines.Count - 1 Do Begin
      If Pos('uses', LowerCase(TrimLeft(ALines[k]))) = 1 Then Begin
        UsesStart := k;
        Break;
      End;
    End;

    If UsesStart = -1 Then
      Exit;

    ClauseText := '';
    For k := UsesStart To ALines.Count - 1 Do Begin
      ClauseText := ClauseText + ' ' + LowerCase(ALines[k]);
      If Pos(';', ALines[k]) > 0 Then Begin
        UsesEnd := k;
        Break;
      End;
    End;

    If Pos('ucoverer', ClauseText) > 0 Then
      Exit;

    If UsesEnd = -1 Then Begin
      ALines.Insert(UsesStart + 1, '  ucoverer;');
      Result := True;
      Exit;
    End;

    LineText := ALines[UsesEnd];
    SemiPos := LastDelimiter(';', LineText);
    If SemiPos = 0 Then Begin
      ALines.Insert(UsesEnd + 1, '  ucoverer;');
      Result := True;
      Exit;
    End;

    PrefixText := Copy(LineText, 1, SemiPos - 1);
    SuffixText := Copy(LineText, SemiPos, Length(LineText));
    ALines[UsesEnd] := PrefixText + ', ucoverer' + SuffixText;
    Result := True;
  End;

  Function FindLineByPrefix(Const ALines: TStringList; Const APrefix: String;
    AStartIndex: Integer): Integer;
  Var
    k: Integer;
    S: String;
  Begin
    Result := -1;
    For k := AStartIndex To ALines.Count - 1 Do Begin
      S := LowerCase(Trim(ALines[k]));
      If Pos(APrefix, S) = 1 Then Begin
        Result := k;
        Exit;
      End;
    End;
  End;

  Function HasCallInRange(Const ALines: TStringList; AStartIndex,
    AEndIndexInclusive: Integer; Const ACallPrefix: String): Boolean; forward;

  Function FindLastLineEquals(Const ALines: TStringList; Const AValue: String): Integer;
  Var
    k: Integer;
  Begin
    Result := -1;
    For k := ALines.Count - 1 Downto 0 Do Begin
      If LowerCase(Trim(ALines[k])) = AValue Then Begin
        Result := k;
        Exit;
      End;
    End;
  End;

  Function FindInitializationEndExclusive(Const ALines: TStringList;
    AInitializationIndex: Integer): Integer;
  Var
    k: Integer;
    S: String;
  Begin
    Result := ALines.Count;
    For k := AInitializationIndex + 1 To ALines.Count - 1 Do Begin
      S := LowerCase(Trim(ALines[k]));
      If (S = 'finalization') Or (S = 'end.') Then Begin
        Result := k;
        Exit;
      End;
    End;
  End;

  Function FindFinalizationEndExclusive(Const ALines: TStringList;
    AFinalizationIndex: Integer): Integer;
  Var
    k: Integer;
  Begin
    Result := ALines.Count;
    For k := AFinalizationIndex + 1 To ALines.Count - 1 Do Begin
      If LowerCase(Trim(ALines[k])) = 'end.' Then Begin
        Result := k;
        Exit;
      End;
    End;
  End;

  Function HasRegisterTestInInitialization(Const ALines: TStringList;
    AInitializationIndex, AInitializationEndExclusive: Integer): Boolean;
  Var
    k: Integer;
    S: String;
  Begin
    Result := False;
    For k := AInitializationIndex + 1 To AInitializationEndExclusive - 1 Do Begin
      S := LowerCase(CodeWithoutLineComment(ALines[k]));
      If Pos('registertest', S) = 1 Then Begin
        Result := True;
        Exit;
      End;
    End;
  End;

  Function EnsureUnitTestProjectCalls(ALines: TStringList;
    Const AProjectSettingsFile: String): Boolean;
  Var
    InitIndex: Integer;
    InitEndExclusive: Integer;
    FinalIndex: Integer;
    FinalEndExclusive: Integer;
    EndDotIndex: Integer;
    InsertIndex: Integer;
    InsertIndent: String;
  Begin
    Result := False;

    InitIndex := FindLineByPrefix(ALines, 'initialization', 0);
    If InitIndex = -1 Then
      Exit;

    InitEndExclusive := FindInitializationEndExclusive(ALines, InitIndex);
    If Not HasRegisterTestInInitialization(ALines, InitIndex, InitEndExclusive) Then
      Exit;

    If Not HasCallInRange(ALines, InitIndex + 1, InitEndExclusive - 1, 'initproject(') Then Begin
      InsertIndex := InitIndex + 1;
      While (InsertIndex < InitEndExclusive) And IsCommentOnlyLine(ALines[InsertIndex]) Do
        Inc(InsertIndex);

      If InsertIndex < ALines.Count Then
        InsertIndent := IndentFromLine(ALines[InsertIndex])
      Else
        InsertIndent := '  ';

      ALines.Insert(InsertIndex, InsertIndent + 'InitProject(''' +
        EscapePascalString(AProjectSettingsFile) + ''');');
      Inc(InitEndExclusive);
      Result := True;
    End;

    FinalIndex := FindLineByPrefix(ALines, 'finalization', 0);
    If FinalIndex = -1 Then Begin
      EndDotIndex := FindLastLineEquals(ALines, 'end.');
      If EndDotIndex = -1 Then
        Exit;

      ALines.Insert(EndDotIndex, 'finalization');
      ALines.Insert(EndDotIndex + 1, '  FinalizeProject();');
      Result := True;
      Exit;
    End;

    FinalEndExclusive := FindFinalizationEndExclusive(ALines, FinalIndex);
    If Not HasCallInRange(ALines, FinalIndex + 1, FinalEndExclusive - 1, 'finalizeproject(') Then Begin
      InsertIndex := FinalIndex + 1;
      While (InsertIndex < FinalEndExclusive) And IsCommentOnlyLine(ALines[InsertIndex]) Do
        Inc(InsertIndex);

      If InsertIndex < ALines.Count Then
        InsertIndent := IndentFromLine(ALines[InsertIndex])
      Else
        InsertIndent := '  ';

      ALines.Insert(InsertIndex, InsertIndent + 'FinalizeProject();');
      Result := True;
    End;
  End;

  Function HasCallInRange(Const ALines: TStringList; AStartIndex,
    AEndIndexInclusive: Integer; Const ACallPrefix: String): Boolean;
  Var
    k: Integer;
    S: String;
    EndIndex: Integer;
  Begin
    Result := False;
    If AStartIndex > AEndIndexInclusive Then
      Exit;

    EndIndex := AEndIndexInclusive;
    If EndIndex >= ALines.Count Then
      EndIndex := ALines.Count - 1;

    For k := AStartIndex To EndIndex Do Begin
      S := LowerCase(Trim(ALines[k]));
      If Pos(ACallPrefix, S) = 1 Then Begin
        Result := True;
        Exit;
      End;
    End;
  End;

  Function InstrumentLprFile(ALines: TStringList; Const ALprFileName: String;
    Out AAddedCalls: Integer; Out AUsesTouched: Boolean): Boolean;
  Var
    InitIdx: Integer;
    CreateFormIdx: Integer;
    RunIdx: Integer;
    LineIndent: String;
    ProjectSettingsFile: String;
  Begin
    Result := False;
    AAddedCalls := 0;
    AUsesTouched := False;
    ProjectSettingsFile := ChangeFileExt(ExtractFileName(ALprFileName), '.ccv');

    If EnsureProgramUsesCoverer(ALines) Then Begin
      AUsesTouched := True;
      Result := True;
    End;

    InitIdx := FindLineByPrefix(ALines, 'application.initialize;', 0);
    If InitIdx <> -1 Then Begin
      CreateFormIdx := FindLineByPrefix(ALines, 'application.createform(', InitIdx + 1);
      If (CreateFormIdx <> -1) And (CreateFormIdx > InitIdx) Then Begin
        If Not HasCallInRange(ALines, InitIdx + 1, CreateFormIdx - 1, 'initproject(') Then Begin
          LineIndent := IndentFromLine(ALines[CreateFormIdx]);
          ALines.Insert(CreateFormIdx, LineIndent + 'InitProject(''' +
            EscapePascalString(ProjectSettingsFile) + ''');');
          Inc(AAddedCalls);
          Result := True;
        End;
      End;
    End;

    RunIdx := FindLineByPrefix(ALines, 'application.run;', 0);
    If RunIdx <> -1 Then Begin
      If Not HasCallInRange(ALines, RunIdx + 1, RunIdx + 3, 'finalizeproject(') Then Begin
        LineIndent := IndentFromLine(ALines[RunIdx]);
        ALines.Insert(RunIdx + 1, LineIndent + 'FinalizeProject();');
        Inc(AAddedCalls);
        Result := True;
      End;
    End;
  End;

  Function BuildQualifiedRoutineName(Const ALines: TStringList;
    ARoutineStartIndex: Integer; Const ARoutineName: String): String;
  Var
    k: Integer;
    ParentName: String;
    CurrentIndent: Integer;
    ParentIndent: Integer;
  Begin
    Result := ARoutineName;
    CurrentIndent := LeadingWhitespaceCount(ALines[ARoutineStartIndex]);

    If (CurrentIndent = 0) Or (Pos('.', ARoutineName) > 0) Then
      Exit;

    For k := ARoutineStartIndex - 1 Downto 0 Do Begin
      If IsRoutineStart(ALines[k], ParentName) Then Begin
        ParentIndent := LeadingWhitespaceCount(ALines[k]);
        If ParentIndent < CurrentIndent Then Begin
          ParentName := BuildQualifiedRoutineName(ALines, k, ParentName);
          Result := ParentName + '.' + ARoutineName;
          Exit;
        End;
      End;
    End;
  End;

  Function FindRoutineBegin(Const ALines: TStringList; AStartIndex,
    ARoutineIndent: Integer): Integer;
  Var
    k: Integer;
  Begin
    Result := -1;
    For k := AStartIndex To ALines.Count - 1 Do Begin
      If IsBeginLine(ALines[k]) Then Begin
        If LeadingWhitespaceCount(ALines[k]) <= ARoutineIndent Then Begin
          Result := k;
          Exit;
        End;
      End;
    End;
  End;

  Function FindEnterMethodCallLineIndex(Const ALines: TStringList;
    ABeginIndex: Integer): Integer;
  Var
    k: Integer;
    S: String;
  Begin
    Result := -1;
    For k := ABeginIndex + 1 To ALines.Count - 1 Do Begin
      S := Trim(ALines[k]);
      If IsCommentOnlyLine(S) Then
        Continue;

      If Pos('entermethod(', LowerCase(S)) = 1 Then
        Result := k;
      Exit;
    End;
  End;

  Function IndentFromLine(Const ALine: String): String;
  Var
    k: Integer;
  Begin
    Result := '';
    For k := 1 To Length(ALine) Do Begin
      If (ALine[k] <> ' ') And (ALine[k] <> #9) Then
        Exit;
      Result := Result + ALine[k];
    End;
  End;

  Function IsExitStatement(Const ALine: String): Boolean;
  Var
    S: String;
  Begin
    S := LowerCase(Trim(ALine));
    Result := (S = 'exit;') Or (Pos('exit(', S) = 1);
  End;

  Function IsLeaveMethodStatement(Const ALine: String): Boolean;
  Var
    S: String;
  Begin
    S := LowerCase(Trim(ALine));
    Result := (S = 'leavemethod;') Or (Pos('leavemethod(', S) = 1);
  End;

  Function BuildLeaveMethodCall(Const AIndent, AUnitName,
    ARoutineName: String): String;
  Begin
    Result := AIndent + 'LeaveMethod(''' + EscapePascalString(AUnitName) +
      ''', ''' + EscapePascalString(ARoutineName) + ''');';
  End;

  Function RoutineCallIndent(Const ALines: TStringList; ABeginIndex,
    AEnterMethodLineIndex: Integer): String;
  Begin
    // Leave should use exactly the same indentation as Enter.
    If (AEnterMethodLineIndex >= 0) And (AEnterMethodLineIndex < ALines.Count) Then
      Result := IndentFromLine(ALines[AEnterMethodLineIndex])
    Else
      Result := IndentFromLine(ALines[ABeginIndex]) + '  ';
  End;

  Function PreviousMeaningfulLineIndex(Const ALines: TStringList;
    AIndex: Integer): Integer;
  Var
    k: Integer;
  Begin
    Result := -1;
    For k := AIndex - 1 Downto 0 Do Begin
      If Not IsCommentOnlyLine(ALines[k]) Then Begin
        Result := k;
        Exit;
      End;
    End;
  End;

  Function FindRoutineEnd(Const ALines: TStringList; ABeginIndex,
    ASearchEndExclusive: Integer): Integer;
  Var
    k: Integer;
    Depth: Integer;
  Begin
    Result := -1;
    Depth := 1;
    For k := ABeginIndex + 1 To ASearchEndExclusive - 1 Do Begin
      If IsCommentOnlyLine(ALines[k]) Then
        Continue;

      If IsBeginLine(ALines[k]) Then
        Inc(Depth)
      Else If IsEndBlockStarter(ALines[k]) Then
        Inc(Depth)
      Else If IsEndLine(ALines[k]) Then Begin
        Dec(Depth);
        If Depth = 0 Then Begin
          Result := k;
          Exit;
        End;
      End;
    End;
  End;

  Function InsertLeaveMethodBeforeExit(Const ALines: TStringList;
    AStartIndex, AEndIndex: Integer; Const AUnitName, ARoutineName: String): Integer;
  Var
    k: Integer;
    Indent: String;
    PrevIndex: Integer;
    TargetLine: String;
  Begin
    Result := 0;
    k := AStartIndex;
    While k < AEndIndex Do Begin
      If IsExitStatement(ALines[k]) Then Begin
        PrevIndex := PreviousMeaningfulLineIndex(ALines, k);
        Indent := IndentFromLine(ALines[k]);
        TargetLine := BuildLeaveMethodCall(Indent, AUnitName, ARoutineName);

        If (PrevIndex = -1) Or (Not IsLeaveMethodStatement(ALines[PrevIndex])) Then Begin
          ALines.Insert(k, TargetLine);
          Inc(Result);
          Inc(AEndIndex);
          Inc(k);
        End
        Else If ALines[PrevIndex] <> TargetLine Then Begin
          ALines[PrevIndex] := TargetLine;
          Inc(Result);
        End;
      End;
      Inc(k);
    End;
  End;

Begin
  Result := True;

  ProjectSettingsFile := ChangeFileExt(AProjectFile, '.ccv');
  ProjectSettings := TProjectSettings.Create;
  Try
    ProjectSettings.LoadFromFile(ProjectSettingsFile);
    ProjectSettings.ClearKnownMethods;

    FoundCount := 0;
    UsesTouchedCount := 0;
    For i := 0 To AFilesToProcess.Count - 1 Do Begin
      CurrentFile := AFilesToProcess[i];
      // Überspringe ucoverer.pas, da diese Datei selbst Teil des Coverers ist
      If LowerCase(ExtractFileName(CurrentFile)) = 'ucoverer.pas' Then
        Continue;

      SourceLines := TStringList.Create;
      Try
        SourceLines.LoadFromFile(CurrentFile);

        // .lpr: Projektstart/-ende instrumentieren.
        If LowerCase(ExtractFileExt(CurrentFile)) = '.lpr' Then Begin
          FileInsertCount := 0;
          LprUsesTouched := False;
          LprChanged := InstrumentLprFile(SourceLines, CurrentFile, FileInsertCount,
            LprUsesTouched);
          If LprUsesTouched Then
            Inc(UsesTouchedCount);
        End;

        ImplementationIndex := FindImplementationLine(SourceLines);
        If ImplementationIndex = -1 Then Begin
          // .lpr files have no implementation section.
          If LowerCase(ExtractFileExt(CurrentFile)) = '.lpr' Then Begin
            // InstrumentLprFile wurde oben bereits ausgeführt.
            If LprChanged Then Begin
              SourceLines.SaveToFile(CurrentFile);
            End;
          End;
          Continue;
        End;

        FileUsesTouched := EnsureImplementationUsesCoverer(SourceLines, ImplementationIndex);
        If FileUsesTouched Then
          Inc(UsesTouchedCount);

        FileInsertCount := 0;

        If AUnitTestProject Then Begin
          If EnsureUnitTestProjectCalls(SourceLines,
            ChangeFileExt(ExtractFileName(AProjectFile), '.ccv')) Then
            Inc(FileInsertCount);
        End;

        aUnitName := ExtractFileNameOnly(CurrentFile);
        j := ImplementationIndex + 1;
        While j < SourceLines.Count Do Begin
          If IsRoutineStart(SourceLines[j], RoutineName) Then Begin
            RoutineIndent := LeadingWhitespaceCount(SourceLines[j]);
            QualifiedRoutineName := BuildQualifiedRoutineName(SourceLines, j, RoutineName);
            BeginIndex := FindRoutineBegin(SourceLines, j + 1, RoutineIndent);
            If BeginIndex <> -1 Then Begin
              EnterMethodLineIndex := FindEnterMethodCallLineIndex(SourceLines, BeginIndex);
              RoutineAlreadyInstrumented := EnterMethodLineIndex <> -1;
              If Not RoutineAlreadyInstrumented Then Begin
                SourceLines.Insert(BeginIndex + 1,
                  IndentFromLine(SourceLines[BeginIndex]) +
                  '  EnterMethod(''' + EscapePascalString(aUnitName) + ''', ''' +
                  EscapePascalString(QualifiedRoutineName) + ''');');
                Inc(FileInsertCount);
                Inc(BeginIndex);
                EnterMethodLineIndex := BeginIndex;
              End
              Else Begin
                // Bestehenden EnterMethod-Aufruf auf das aktuelle Namensschema
                // normalisieren (wichtig fuer verschachtelte Routinen).
                If Trim(SourceLines[EnterMethodLineIndex]) <>
                  Trim(IndentFromLine(SourceLines[EnterMethodLineIndex]) +
                  'EnterMethod(''' + EscapePascalString(aUnitName) + ''', ''' +
                  EscapePascalString(QualifiedRoutineName) + ''');') Then Begin
                  SourceLines[EnterMethodLineIndex] :=
                    IndentFromLine(SourceLines[EnterMethodLineIndex]) +
                    'EnterMethod(''' + EscapePascalString(aUnitName) + ''', ''' +
                    EscapePascalString(QualifiedRoutineName) + ''');';
                  Inc(FileInsertCount);
                End;
              End;

              // Methode immer erfassen: entweder bereits instrumentiert
              // oder soeben mit EnterMethod versehen.
              ProjectSettings.AddKnownMethod(aUnitName, QualifiedRoutineName);
              Inc(FoundCount);

              RoutineEnd := FindRoutineEnd(SourceLines, BeginIndex, SourceLines.Count);
              If RoutineEnd <> -1 Then Begin
                ExitCount := InsertLeaveMethodBeforeExit(SourceLines, BeginIndex + 1,
                  RoutineEnd, aUnitName, QualifiedRoutineName);
                Inc(FileInsertCount, ExitCount);

                // Nach möglichen Einfügungen neu ermitteln, damit die Indizes wieder stimmen.
                RoutineEnd := FindRoutineEnd(SourceLines, BeginIndex, SourceLines.Count);

                // Füge LeaveMethod vor dem finalen End; der Routine ein (falls nicht schon vorhanden).
                If RoutineEnd <> -1 Then Begin
                  PrevMeaningfulIndex := PreviousMeaningfulLineIndex(SourceLines,
                    RoutineEnd);
                  RoutineName := BuildLeaveMethodCall(
                    RoutineCallIndent(SourceLines, BeginIndex,
                    EnterMethodLineIndex), aUnitName,
                    QualifiedRoutineName);
                  If (PrevMeaningfulIndex = -1) Or
                    (Not IsLeaveMethodStatement(SourceLines[PrevMeaningfulIndex])) Then Begin
                    SourceLines.Insert(RoutineEnd, RoutineName);
                    Inc(FileInsertCount);
                    Inc(RoutineEnd);
                  End
                  Else If SourceLines[PrevMeaningfulIndex] <> RoutineName Then Begin
                    SourceLines[PrevMeaningfulIndex] := RoutineName;
                    Inc(FileInsertCount);
                  End;
                End;

                // Nicht hinter das Routinenende springen, sonst werden
                // nested Routinen uebersprungen.
                Inc(j);
                Continue;
              End;

              Inc(j);
              Continue;
            End;
          End;

          Inc(j);
        End;

        If (FileInsertCount > 0) Or FileUsesTouched Then
          SourceLines.SaveToFile(CurrentFile);
      Finally
        SourceLines.Free;
      End;
    End;

    WriteLn('EnterMethods total: ', FoundCount);    

    ProjectSettings.SaveToFile(ProjectSettingsFile);
    WriteLn('Project settings saved: ', ProjectSettingsFile, ' (', ProjectSettings.GetMethodCount, ' known methods)');
  Finally
    ProjectSettings.Free;
  End;
End;

Function TCodeCoverer.DelCoverageMeasurement(Const AFilesToProcess: TStringList;
  AUnitTestProject: Boolean): Boolean;
Var
  i: Integer;
  CurrentFile: String;
  SourceLines: TStringList;
  FileChanged: Boolean;
  DeleteCount: Integer;
  UsesTouchedCount: Integer;

  Function RemoveUcovererFromUses(ALines: TStringList): Boolean;
  Var
    k: Integer;
    ScanIndex: Integer;
    UsesStart: Integer;
    UsesEnd: Integer;
    LineText: String;
    CodePart: String;
    CommentPart: String;
    CommentPos: Integer;
    ClauseTouched: Boolean;
    LineChanged: Boolean;

    Function CodeWithoutLineComment(Const ALine: String): String;
    Var
      aCommentPos: Integer;
    Begin
      aCommentPos := Pos('//', ALine);
      If aCommentPos > 0 Then
        Result := Trim(Copy(ALine, 1, aCommentPos - 1))
      Else
        Result := Trim(ALine);
    End;

    Function RemoveUcovererFromCode(Const ACode: String; Out AChanged: Boolean): String;
    Var
      Prev: String;
    Begin
      Result := ACode;

      Result := StringReplace(Result, ', ucoverer', '', [rfIgnoreCase, rfReplaceAll]);
      Result := StringReplace(Result, ',ucoverer', '', [rfIgnoreCase, rfReplaceAll]);
      Result := StringReplace(Result, 'ucoverer,', '', [rfIgnoreCase, rfReplaceAll]);
      Result := StringReplace(Result, 'ucoverer;', ';', [rfIgnoreCase, rfReplaceAll]);
      Result := StringReplace(Result, 'uses ucoverer', 'uses ', [rfIgnoreCase, rfReplaceAll]);
      Result := StringReplace(Result, ' ucoverer ', ' ', [rfIgnoreCase, rfReplaceAll]);

      Repeat
        Prev := Result;
        Result := StringReplace(Result, ',,', ',', [rfReplaceAll]);
        Result := StringReplace(Result, ', ,', ',', [rfReplaceAll]);
        Result := StringReplace(Result, ', ;', ';', [rfReplaceAll]);
        Result := StringReplace(Result, '  ', ' ', [rfReplaceAll]);
      Until Prev = Result;

      AChanged := Result <> ACode;
    End;

    Function IsEmptyUsesClause(Const AStart, AEnd: Integer): Boolean;
    Var
      ClauseCode: String;
      p: Integer;
    Begin
      ClauseCode := '';
      For p := AStart To AEnd Do
        ClauseCode := ClauseCode + ' ' + CodeWithoutLineComment(ALines[p]);

      ClauseCode := LowerCase(Trim(ClauseCode));
      If Pos('uses', ClauseCode) = 1 Then
        Delete(ClauseCode, 1, Length('uses'));
      ClauseCode := Trim(ClauseCode);

      If (Length(ClauseCode) > 0) And (ClauseCode[Length(ClauseCode)] = ';') Then
        Delete(ClauseCode, Length(ClauseCode), 1);
      ClauseCode := Trim(ClauseCode);

      Result := ClauseCode = '';
    End;
  Begin
    Result := False;
    ScanIndex := 0;

    While ScanIndex < ALines.Count Do Begin
      UsesStart := -1;
      UsesEnd := -1;

      // Finde nächste uses-Klausel ab ScanIndex.
      For k := ScanIndex To ALines.Count - 1 Do Begin
        If Pos('uses', LowerCase(TrimLeft(ALines[k]))) = 1 Then Begin
          UsesStart := k;
          Break;
        End;
      End;

      If UsesStart = -1 Then
        Exit;

      // Finde Ende der uses-Klausel (;)
      For k := UsesStart To ALines.Count - 1 Do Begin
        If Pos(';', ALines[k]) > 0 Then Begin
          UsesEnd := k;
          Break;
        End;
      End;

      If UsesEnd = -1 Then
        Exit;

      ClauseTouched := False;
      For k := UsesStart To UsesEnd Do Begin
        LineText := ALines[k];
        CommentPos := Pos('//', LineText);
        If CommentPos > 0 Then Begin
          CodePart := Copy(LineText, 1, CommentPos - 1);
          CommentPart := Copy(LineText, CommentPos, Length(LineText));
        End
        Else Begin
          CodePart := LineText;
          CommentPart := '';
        End;

        CodePart := RemoveUcovererFromCode(CodePart, LineChanged) + CommentPart;
        If LineChanged Then Begin
          ClauseTouched := True;
          ALines[k] := CodePart;
        End;
      End;

      If ClauseTouched Then Begin
        Result := True;

        // Falls die uses-Klausel nach dem Entfernen leer ist: komplett loeschen.
        If IsEmptyUsesClause(UsesStart, UsesEnd) Then Begin
          For k := UsesEnd Downto UsesStart Do
            ALines.Delete(k);
          ScanIndex := UsesStart;
        End
        Else
          ScanIndex := UsesEnd + 1;
      End
      Else
        ScanIndex := UsesEnd + 1;
    End;
  End;

  Function DeleteMethodCalls(ALines: TStringList; Const AMethodName: String): Integer;
  Var
    k: Integer;
    S: String;

    Function CodeWithoutLineComment(Const ALine: String): String;
    Var
      CommentPos: Integer;
    Begin
      CommentPos := Pos('//', ALine);
      If CommentPos > 0 Then
        Result := Trim(Copy(ALine, 1, CommentPos - 1))
      Else
        Result := Trim(ALine);
    End;
  Begin
    Result := 0;
    k := 0;
    While k < ALines.Count Do Begin
      S := LowerCase(CodeWithoutLineComment(ALines[k]));

      If (Pos(AMethodName + '(', S) = 1) Or (S = AMethodName + ';') Then Begin
        ALines.Delete(k);
        Inc(Result);
        Continue;
      End;

      Inc(k);
    End;
  End;

Begin
  Result := True;

  If AUnitTestProject Then Begin
    // Aktuell keine abweichende Delete-Logik notwendig.
  End;

  DeleteCount := 0;
  UsesTouchedCount := 0;

  For i := 0 To AFilesToProcess.Count - 1 Do Begin
    CurrentFile := AFilesToProcess[i];
    // Überspringe ucoverer.pas, da diese Datei selbst Teil des Coverers ist.
    If LowerCase(ExtractFileName(CurrentFile)) = 'ucoverer.pas' Then
      Continue;

    SourceLines := TStringList.Create;
    Try
      SourceLines.LoadFromFile(CurrentFile);
      FileChanged := False;

      // Entferne ucoverer aus uses
      If RemoveUcovererFromUses(SourceLines) Then Begin
        Inc(UsesTouchedCount);
        FileChanged := True;
      End;

      // Entferne EnterMethod Aufrufe
      DeleteCount := DeleteMethodCalls(SourceLines, 'entermethod');
      If DeleteCount > 0 Then Begin
        FileChanged := True;
        WriteLn('Removed ', DeleteCount, ' EnterMethod calls');
      End;

      // Entferne LeaveMethod Aufrufe
      DeleteCount := DeleteMethodCalls(SourceLines, 'leavemethod');
      If DeleteCount > 0 Then Begin
        FileChanged := True;
        WriteLn('Removed ', DeleteCount, ' LeaveMethod calls');
      End;

      // Entferne InitProject Aufrufe
      DeleteCount := DeleteMethodCalls(SourceLines, 'initproject');
      If DeleteCount > 0 Then Begin
        FileChanged := True;
        WriteLn('Removed ', DeleteCount, ' InitProject calls');
      End;

      // Entferne FinalizeProject Aufrufe
      DeleteCount := DeleteMethodCalls(SourceLines, 'finalizeproject');
      If DeleteCount > 0 Then Begin
        FileChanged := True;
        WriteLn('Removed ', DeleteCount, ' FinalizeProject calls');
      End;

      If FileChanged Then Begin
        SourceLines.SaveToFile(CurrentFile);
        WriteLn('Cleaned coverage measurement from: ', CurrentFile);
      End;
    Finally
      SourceLines.Free;
    End;
  End;

  WriteLn('Uses clauses touched: ', UsesTouchedCount);
End;

Function TCodeCoverer.Execute(Const AProjectFile: String; AAction: TCoverageAction;
  Const ARuleFile: String; AUnitTestProject: Boolean): Boolean;
Const
  ACTION_NAMES: Array[TCoverageAction] Of String = ('add', 'del');
Var
  FilesToProcess: TStringList;
Begin
  Result := False;
  FilesToProcess := ActiveProjectFiles(AProjectFile);
  Try
    WriteLn('Project file: ', AProjectFile);
    WriteLn('Action: ', ACTION_NAMES[AAction]);

    If ARuleFile <> '' Then
      WriteLn('Rule file: ', ARuleFile)
    Else
      WriteLn('Rule file: <none>');

    If AUnitTestProject Then
      WriteLn('Mode: unittestproject')
    Else
      WriteLn('Mode: default');

    WriteLn('Files to process: ', FilesToProcess.Count);

    If Not ValidateFilesToProcess(FilesToProcess) Then
      Exit;

    Case AAction Of
      caAddMeasurement:
        Result := AddCoverageMeasurement(AProjectFile, FilesToProcess,
          AUnitTestProject);
      caDeleteMeasurement:
        Result := DelCoverageMeasurement(FilesToProcess, AUnitTestProject);
    End;
  Finally
    FilesToProcess.Free;
  End;
End;

End.

