---
name: vault-api-traps
description: >-
  Facts about the Autodesk Vault API (the Vault SDK web services) that make code give a wrong answer with no error:
  whole-word search, search operators and dates, paging with a bookmark, master ids and version ids, the state and
  category of old file versions, null arrays, error numbers, and threads and sign-out in an extension. Use when writing
  or fixing C# or VB.NET code that calls the Vault API (a Vault Client extension, a job, an event handler, or a script),
  when a Vault search finds too little, or when a call fails with a VaultServiceErrorException.
---

# Vault API traps

These facts are for the web services of the Vault SDK (`Autodesk.Connectivity.WebServices`). They were checked on Vault
2025 and 2027.

## Search

`DocumentService.FindFilesBySearchConditions`, and the same method for folders, items, change orders and custom entities.

| `SrchOper` | Meaning | `SrchOper` | Meaning |
|---|---|---|---|
| 1 | Contains | 6 | Greater |
| 2 | Does not contain | 7 | Greater or equal |
| 3 | Equals | 8 | Less |
| 4 | Is empty | 9 | Less or equal |
| 5 | Is not empty | 10 | Not equal |

- **Contains compares whole words.** `ABC-10` does not find `ABC-1001`, and the result is an empty list with no error.
  Use `*` for the missing part: `ABC-10*`, `*bracket*`. Case and the order of the words have no effect.
- `*` is a wildcard in Equals too.
- `PropTyp` `AllProperties` and `AllPropertiesAndContent` accept only Contains.
- `SrchRule` `Must` is AND, and `May` is OR. `MustNot` is reserved.
- A date is text in UTC, in the format `MM/dd/yyyy HH:mm:ss`. Convert a local date first.
- A yes or no property compares with `True` and `False`.
- A null array of conditions is an error. An array with no elements is correct, and finds everything.
- `SrchStatus.IndxStatus` tells if the index is complete. When it is not, a match can be missing.

### Read all pages

The server decides the page size, so one call is almost never the full result.

```csharp
string bookmark = string.Empty;
SrchStatus? status = null;
List<File> files = [];

do
{
    File[]? page = documentService.FindFilesBySearchConditions(
        conditions, sortConditions, folderIds: null, recurseFolders: true, latestOnly: true, ref bookmark, out status);

    if (page is null)
        break;

    files.AddRange(page);
}
while (string.IsNullOrEmpty(bookmark) is false);
```

- The method returns null, not an empty array, when nothing matches.
- The last page has an empty bookmark. `SrchStatus.TotalHits` is the count of all pages.

## Ids

- `MasterId` is the same for all versions of a file or an item. `Id` is one version. Read the parameter name: a method
  with `fileMasterId` gives an error or a different file for a `fileId`.
- A `Find...ByIds` method returns an object with `Id` -1 for an entity that does not exist, or that the user cannot see.
  The `Get...` method throws for the same id.
- The entity class ids are `FILE`, `FLDR`, `ITEM`, `CO` (change order) and `CUSTENT` (custom entity).

## Old versions

- **The state and the category of an old file version can be wrong.** `File.FileLfCyc.LfCycStateName` and `File.Cat` can
  hold a value that the file got later. For the values at the time, read the properties with the system names
  `State(Ver)` and `CategoryName(Ver)`. `File.FileRev.Label` is correct.
- Several properties have the same pair: `State` is the value now, and `State (Historical)` is the value of that version.

## Properties

- The display name of a property can be different in each vault, and an administrator can change it. In code, find a
  system property by `PropDef.SysName`.
- `PropertyService.GetProperties` gives no entry for a property without a value.
- An `Item` has only `LfCycStateId`. `LifeCycleService.GetLifeCycleStatesByIds` gives the name.

## Methods with a name that says "Get"

Not every `Get` method only reads. Some reserve a number, and some give a ticket for a download. Read the documentation
of the method before you put it in code that must not change the vault.

## Errors

- The message of a `VaultServiceErrorException` is usually only a number. The page "Server Error Codes" in the help of
  the Vault SDK has the names.

| Number | Meaning |
|---|---|
| 300 | The session is over. The user must sign in again |
| 303 | The user does not have the permission |
| 1013 | No file with that id or version, or the user cannot see it |
| 1024 | No folder with that path or id, or the user cannot see it |
| 1350 | No item with that number |
| 1608 | No change order with that number |

- "Not found" and "no permission" can give the same number. Do not tell a user that something does not exist.

## An extension of the Vault Client

- **Match the runtime of the client.** An extension loads into its process: .NET Framework 4.8 for Vault 2025, .NET 8
  for Vault 2026, and .NET 10 for Vault 2027.
- The assembly needs `ApiVersionAttribute` with the version of the release (18.0 for 2025, 19.0 for 2026, 20.0 for 2027)
  and `ExtensionIdAttribute` with a GUID that never changes.
- The client loads each folder in `%ProgramData%\Autodesk\Vault <year>\Extensions` that has a `.vcet.config` file. It
  locks the assembly, so close the client before you copy a new build.
- Vault 2025 has no `AssemblyLoadContext`, so a NuGet package in an extension can clash with the copy that the client or
  another extension loaded.
- The SDK does not say that the service objects of the client are safe on two threads. On another thread, make a
  `WebServiceManager` from `WebServiceCredentials` and dispose it.
- Check `WebServiceCredentials.RequiresSignOut` first. When it is true, a dispose of the new `WebServiceManager` signs
  the user out of the Vault Client.
- The user can sign out, or sign in to another vault, at any time. Do not keep a connection after `OnLogOff`.

## Before a write

Do not change a production vault to test code. Use a vault that its owner calls a test vault. Ask the user before a check
in, a property change, a lifecycle change or a deletion, because other people see the result and there is no undo.
