/**
 * The UK employer and UK address rows of a claim (Claimant_Company__c) as the portal's forms save them, when the form
 * says which rows it holds (audit of 22/11/2026, finding A5).
 *
 * Before, the forms sent no row Ids. The long form's rows were found again by Name: an employer that came from the
 * Short Form and was renamed in the long form (the "Did you mean ... Use it" button does exactly that) left the old
 * row on the claim beside the new one, and both names went to the IPCBR1; a row removed with the bin button stayed. A
 * save also deleted and created the rows again, so their Ids changed every minute.
 *
 * A form that knows its rows sends, with each list:
 *   - recordId on every row it loaded (the Id the details answer gave it);
 *   - clientKey on every row, a text of its own, answered back on the row once saved so the form learns the Id of a
 *     row it has just created (BP_ResponseWrappers.CompaniesWrapper.clientKey);
 *   - changed = false on a loaded row the person did not touch;
 *   - was on a row the person changed: the row as the form last had it from, or sent it to, Salesforce (most recent
 *     first). It is how a row is found again when its Id is not known or no longer good;
 *   - "<list>Removed": the Ids of the loaded rows removed with the bin button ([] when none). The list being there is
 *     what tells this class the form knows its rows; a form that does not send it is saved as before, by BP_PortalUtils;
 *   - "<list>Dropped": rows the form wants gone, each with every picture Salesforce may hold of it (most recent first)
 *     and, when the form knows it, its recordId: a row removed with the bin button (its Id is in "Removed" as well), or
 *     a row whose every field the person cleared (its Id is only here).
 *
 * What a save then does to a list (one person, employers or addresses):
 *   - a row with a recordId is UPDATED in place (a rename is a rename); untouched (changed = false) it is left as
 *     Salesforce has it, so a correction made on the Claim page or in the IPCBR1 Editor while the form was open stays.
 *     Whose row it is (Is_Partner__c) never changes with an edit;
 *   - a row the form sends that is not a whole row (an employer without a name, an address without country or start
 *     date; BP_PortalUtils hands it over as null) is NEVER written and NEVER deleted: Salesforce keeps the last version
 *     it saved, and the form shows the person what is missing. It still answers for its row (by its Id, or found by what
 *     it "was" when the Id is not good), so no other row of the form can take that row and the form is told its Id.
 *     Round 5 (fourth review, 24/11/2026): round 4 deleted such a row when its "was" held a row, and an address whose
 *     start date was cleared was gone from the claim while the form still showed its postcode, lines and town. Nothing
 *     in the form's list is deleted now, whatever it holds: only the bin button ("Removed", "Dropped") and a row the
 *     person emptied completely ("Dropped") delete;
 *   - a row in "<list>Removed" is DELETED, when it is a row of this claim and of this list;
 *   - a row without a recordId, or with one Salesforce no longer has (the team deleted the row, or a save that sends
 *     no Ids built the list again), is looked for by its whole picture (name, dates, town, postcode, the two address
 *     lines): what the row "was", most recent first, then what it is now. Only among the rows of the same person that
 *     no form row answers for and that the portal itself made (created by the user this request runs as): a row the
 *     team added on the Claim page while logged in as another user is never taken for one of the form's. Every row of
 *     the list gets this look before any row is saved. Found, that row is updated (an untouched row is only told its new
 *     Id). Not found: an untouched row is dropped (it was deleted in Salesforce), any other is INSERTED. Never by the
 *     name alone (review of 24/11/2026, round 3: a stale row was written onto another row of the same name the form had
 *     never loaded, and the bin then deleted it): a row of one name that the form cannot tell apart becomes a second
 *     row, which the person can see and bin, rather than another row overwritten;
 *   - a row in "<list>Dropped", after every row of the form has been found: with a recordId Salesforce has (a row of
 *     this claim and of this list) it goes by that Id only, and is DELETED when no form row answers for it and
 *     Salesforce still holds it as one of the pictures the entry carries (changed meanwhile by someone else, it stays;
 *     binned, its Id in "Removed" has deleted it already). With a recordId Salesforce no longer has (the row was made
 *     again under a new Id by the Short Form's Finish or by a tab of the portal of before, which delete and make the
 *     rows in one go), the one row of exactly one of its pictures, found as above among the portal's own rows that no
 *     form row answers for, and made at or after that Id left the claim (the Recycle Bin's SystemModstamp): never an
 *     older row of the same picture (a bin sent again after the answer of the save that deleted it was lost, while
 *     another tab had typed the same employer), and nothing when the Recycle Bin no longer has the row. Without a
 *     recordId (a row binned before its Id arrived), the one row of exactly one of its pictures, found as above.
 *     A "Dropped" row is never created;
 *   - a row the form never had (loaded, or saved itself) is never deleted, and never touched unless it is found by its
 *     picture as above.
 * The Short Form (anyPerson) shows the rows of both people in the list of its track: a row it loaded is found by its Id
 * whoever it belongs to, and stays that person's row when it is edited. A row it does not find by its Id is looked for
 * among the track person's rows only, so a row of the wife never lands on the husband's row of the same picture.
 */
public with sharing class XpPortalRows {

    /** One row as the form sent it. */
    public class Sent {
        // As it would be inserted (BP_PortalUtils builds it with the mapping it always had); null = not a real row
        public Claimant_Company__c row;
        public String recordId;
        public String clientKey;
        public Boolean changed;
        // The row as the form had it before, most recent first (built the same way, only real rows); null or empty =
        // no earlier state
        public List<Claimant_Company__c> was;
        public Sent(Claimant_Company__c row, String recordId, String clientKey, Boolean changed) {
            this(row, recordId, clientKey, changed, null);
        }
        public Sent(Claimant_Company__c row, String recordId, String clientKey, Boolean changed, List<Claimant_Company__c> was) {
            this.row = row;
            this.recordId = recordId;
            this.clientKey = clientKey;
            this.changed = changed;
            this.was = was;
        }
    }

    // Rows saved or recognised in this transaction: Id -> the key the form gave the row
    private static Map<Id, String> keys = new Map<Id, String>();

    /** The form's own key of a row it sent in this request (null for any other row). */
    public static String keyOf(Id rowId) {
        return rowId == null ? null : keys.get(rowId);
    }

    /** The form sent "<list>Removed" (even empty): it knows its rows. */
    public static Boolean knowsRows(List<String> removed) {
        return removed != null;
    }

    public static void save(Id claimId, Boolean isAddress, Boolean isPartner, Boolean anyPerson, List<Sent> sent, List<String> removed) {
        save(claimId, isAddress, isPartner, anyPerson, sent, removed, null);
    }

    /**
     * Saves one list of a claim. isAddress / isPartner: which list (UK addresses or UK employers; the spouse's or the
     * claimant's). anyPerson: the Short Form shows the rows of both people in the list of its track, so a row it
     * loaded is found by its Id whoever it belongs to; a new row is the track person's.
     */
    public static void save(Id claimId, Boolean isAddress, Boolean isPartner, Boolean anyPerson, List<Sent> sent, List<String> removed, List<Sent> dropped) {
        if (claimId == null) {
            return;
        }
        Id portal = UserInfo.getUserId();
        Map<Id, Claimant_Company__c> known = new Map<Id, Claimant_Company__c>();
        // The rows a row of the form may be found among by its picture: the same person's, made by the portal
        List<Claimant_Company__c> ours = new List<Claimant_Company__c>();
        for (Claimant_Company__c row : [
            SELECT Id, Name, Is_Partner__c, From_Date__c, To_Date__c, City__c, Postcode__c, Address1__c, Address2__c, CreatedById, CreatedDate
            FROM Claimant_Company__c
            WHERE Basic__c = :claimId AND Is_Addresses__c = :isAddress
            ORDER BY CreatedDate, Id
        ]) {
            if (row.Is_Partner__c == isPartner && row.CreatedById == portal) {
                ours.add(row);
            }
            if (anyPerson || row.Is_Partner__c == isPartner) {
                known.put(row.Id, row);
            }
        }
        if (sent == null) {
            sent = new List<Sent>();
        }

        // The rows the form answers for: first come, first served when two rows carry the same Id
        Map<Integer, Id> idOf = new Map<Integer, Id>();
        Set<Id> answeredFor = new Set<Id>();
        for (Integer i = 0; i < sent.size(); i++) {
            Id rowId = sent[i] == null ? null : asId(sent[i].recordId);
            if (rowId != null && known.containsKey(rowId) && !answeredFor.contains(rowId)) {
                idOf.put(i, rowId);
                answeredFor.add(rowId);
            }
        }

        List<Claimant_Company__c> toDelete = new List<Claimant_Company__c>();
        if (removed != null) {
            Set<Id> seen = new Set<Id>();
            for (String raw : removed) {
                Id rowId = asId(raw);
                if (rowId != null && known.containsKey(rowId) && !answeredFor.contains(rowId) && seen.add(rowId)) {
                    toDelete.add(new Claimant_Company__c(Id = rowId));
                    answeredFor.add(rowId);
                }
            }
        }

        // The rows Salesforce does not have under the Id sent, or that came without one: by their picture, all of them
        // before any row is saved. A row that is not a whole row (row == null) only by what it was: it is never
        // written, but the row it was is still the form's
        Map<Integer, Id> foundAs = new Map<Integer, Id>();
        for (Integer i = 0; i < sent.size(); i++) {
            Sent s = sent[i];
            if (s == null || idOf.containsKey(i)) {
                continue;
            }
            Id same;
            if (s.row == null) {
                same = byPictures(s.was, null, ours, answeredFor);
            } else {
                same = untouched(s) ? byPicture(s.row, ours, answeredFor) : byPictures(s.was, s.row, ours, answeredFor);
            }
            if (same != null) {
                answeredFor.add(same);
                foundAs.put(i, same);
            }
        }

        List<Claimant_Company__c> toUpdate = new List<Claimant_Company__c>();
        List<Claimant_Company__c> toInsert = new List<Claimant_Company__c>();
        List<String> insertKeys = new List<String>();
        for (Integer i = 0; i < sent.size(); i++) {
            Sent s = sent[i];
            if (s == null) {
                continue;
            }
            Id rowId = idOf.get(i);
            if (rowId != null) {
                remember(rowId, s.clientKey);
                // not a whole row (round 5): neither written nor deleted, Salesforce keeps its last version
                if (s.changed != false && s.row != null) {
                    toUpdate.add(forUpdate(s.row, rowId));
                }
                continue;
            }
            Id same = foundAs.get(i);
            if (s.row == null || untouched(s)) {
                // Not a whole row: nothing written, the form is told the Id of the row it was. Loaded and untouched:
                // deleted in Salesforce, nothing to do; built again by a save that sends no Ids, the same row is there
                // under a new Id, which the form is told; nothing is written.
                remember(same, s.clientKey);
                continue;
            }
            if (same != null) {
                remember(same, s.clientKey);
                toUpdate.add(forUpdate(s.row, same));
            } else {
                toInsert.add(s.row);
                insertKeys.add(s.clientKey);
            }
        }
        // After the rows of the form, so that a row the form still shows is never taken for one it binned or emptied
        if (dropped != null && !dropped.isEmpty()) {
            Map<Id, Datetime> goneAt = deletedAt(claimId, isAddress, dropped, known);
            for (Sent d : dropped) {
                if (d == null) {
                    continue;
                }
                List<Claimant_Company__c> pictures = new List<Claimant_Company__c>();
                if (d.row != null) {
                    pictures.add(d.row);
                }
                if (d.was != null) {
                    pictures.addAll(d.was);
                }
                Id rowId = asId(d.recordId);
                if (rowId != null && known.containsKey(rowId)) {
                    // its Id is good: that row and no other, and only as the form knew it
                    if (!answeredFor.contains(rowId) && isOneOf(known.get(rowId), pictures)) {
                        answeredFor.add(rowId);
                        toDelete.add(new Claimant_Company__c(Id = rowId));
                    }
                    continue;
                }
                // Its Id is no longer good: only a row made since that row left Salesforce (the Short Form's Finish and a
                // tab of the portal of before delete the rows and make them again in one go), never an older row of the
                // same picture (the binned row deleted by an earlier save whose answer was lost, while another tab had
                // typed the same employer); nothing when the Recycle Bin no longer says when it left
                Datetime since = null;
                if (rowId != null) {
                    since = goneAt.get(rowId);
                    if (since == null) {
                        continue;
                    }
                }
                // no Id, or one gone as above: only a row that is exactly what the form had, made by the portal (never
                // by its name: the team may have added that employer)
                Id same = byPictures(pictures, null, ours, answeredFor, since);
                if (same != null) {
                    answeredFor.add(same);
                    toDelete.add(new Claimant_Company__c(Id = same));
                }
            }
        }

        if (!toDelete.isEmpty()) {
            delete toDelete;
        }
        if (!toUpdate.isEmpty()) {
            update toUpdate;
        }
        if (!toInsert.isEmpty()) {
            insert toInsert;
            for (Integer i = 0; i < toInsert.size(); i++) {
                remember(toInsert[i].Id, insertKeys[i]);
            }
        }
    }

    private static void remember(Id rowId, String clientKey) {
        if (rowId != null && String.isNotBlank(clientKey)) {
            keys.put(rowId, clientKey);
        }
    }

    // Loaded with an Id and not touched in the form
    private static Boolean untouched(Sent s) {
        return String.isNotBlank(s.recordId) && s.changed == false;
    }

    // Salesforce holds the row as one of the pictures the form knew of it
    private static Boolean isOneOf(Claimant_Company__c current, List<Claimant_Company__c> pictures) {
        if (current == null || pictures == null) {
            return false;
        }
        String now = picture(current);
        for (Claimant_Company__c before : pictures) {
            if (before != null && picture(before) == now) {
                return true;
            }
        }
        return false;
    }

    // A text that is an Id (15 or 18 characters); anything else is no Id. Whether it is a row of this claim and of
    // this list is the caller's question (the rows it read). No look at the kind of record here: for an Id-shaped
    // text with a prefix the org does not know, Id.getSobjectType() throws and the whole save would fail.
    @TestVisible
    private static Id asId(String text) {
        if (String.isBlank(text)) {
            return null;
        }
        String value = text.trim();
        try {
            return value instanceof Id ? (Id) value : null;
        } catch (Exception e) {
            return null;
        }
    }

    // What the form wrote on a row it holds. The claim, the kind of list, whose row it is (Is_Partner__c) and who first
    // saved the row (isFullForm__c, Saved_By_Short_Form__c) stay as they are.
    private static Claimant_Company__c forUpdate(Claimant_Company__c src, Id rowId) {
        return new Claimant_Company__c(
            Id = rowId,
            Name = src.Name,
            Address1__c = src.Address1__c,
            Address2__c = src.Address2__c,
            City__c = src.City__c,
            Country__c = src.Country__c,
            Country_Type__c = src.Country_Type__c,
            Postcode__c = src.Postcode__c,
            From_Date__c = src.From_Date__c,
            To_Date__c = src.To_Date__c,
            Address_Validated__c = src.Address_Validated__c == true,
            Verification_Status__c = src.Verification_Status__c,
            Was_Cleansed__c = src.Was_Cleansed__c == true
        );
    }

    // When each Dropped row whose Id Salesforce no longer has left this claim's list: from the Recycle Bin (IsDeleted,
    // SystemModstamp = when it was deleted). An Id that is not there (purged, never a row of this list) has no time
    private static Map<Id, Datetime> deletedAt(Id claimId, Boolean isAddress, List<Sent> dropped, Map<Id, Claimant_Company__c> known) {
        Set<Id> gone = new Set<Id>();
        for (Sent d : dropped) {
            Id rowId = d == null ? null : asId(d.recordId);
            if (rowId != null && !known.containsKey(rowId)) {
                gone.add(rowId);
            }
        }
        Map<Id, Datetime> out = new Map<Id, Datetime>();
        if (gone.isEmpty()) {
            return out;
        }
        for (Claimant_Company__c row : [
            SELECT Id, SystemModstamp FROM Claimant_Company__c
            WHERE Id IN :gone AND Basic__c = :claimId AND Is_Addresses__c = :isAddress AND IsDeleted = true
            ALL ROWS
        ]) {
            out.put(row.Id, row.SystemModstamp);
        }
        return out;
    }

    // The row that is exactly one of these pictures: what the row was (most recent first), then what it is now
    private static Id byPictures(List<Claimant_Company__c> was, Claimant_Company__c now, List<Claimant_Company__c> ours, Set<Id> answeredFor) {
        return byPictures(was, now, ours, answeredFor, null);
    }

    // ... made at or after `since` when there is one
    private static Id byPictures(List<Claimant_Company__c> was, Claimant_Company__c now, List<Claimant_Company__c> ours, Set<Id> answeredFor, Datetime since) {
        if (was != null) {
            for (Claimant_Company__c before : was) {
                Id same = before == null ? null : byPicture(before, ours, answeredFor, since);
                if (same != null) {
                    return same;
                }
            }
        }
        return now == null ? null : byPicture(now, ours, answeredFor, since);
    }

    // The row the portal made for the same person that no form row answers for and that holds exactly what this one holds
    private static Id byPicture(Claimant_Company__c row, List<Claimant_Company__c> ours, Set<Id> answeredFor) {
        return byPicture(row, ours, answeredFor, null);
    }

    private static Id byPicture(Claimant_Company__c row, List<Claimant_Company__c> ours, Set<Id> answeredFor, Datetime since) {
        String wanted = picture(row);
        for (Claimant_Company__c candidate : ours) {
            if (!answeredFor.contains(candidate.Id) && picture(candidate) == wanted && (since == null || candidate.CreatedDate >= since)) {
                return candidate.Id;
            }
        }
        return null;
    }

    // Everything the person types on a row. Not the country (round 5 looked at it again): the code on a row is derived
    // (Lived & Worked writes the code of the place it picks, the IPCBR1 Editor's fingerprint leaves it out for that
    // reason), so with it a row whose code is not the one the form holds would no longer be found, a stale bin would
    // delete nothing and a stale edit would make a second row; and without it nothing is taken for another row in
    // practice (production, 24/11/2026: all 65 rows GBR / United Kingdom, no two rows of one picture). Nor the address
    // check marks.
    private static String picture(Claimant_Company__c row) {
        return text(row.Name) + '|' + String.valueOf(row.From_Date__c) + '|' + String.valueOf(row.To_Date__c) + '|' + text(row.City__c)
            + '|' + text(row.Postcode__c) + '|' + text(row.Address1__c) + '|' + text(row.Address2__c);
    }

    private static String text(String value) {
        return value == null ? '' : value.trim().toLowerCase();
    }
}