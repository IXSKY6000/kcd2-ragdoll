"""Generate two matched Warhorse table patches for human HitDeath fragments.

The CSV holds only the identifiers and selector values for the on-foot NPC
deaths. Run this module with the path to Libs/Tables/action to refresh it.
Building the mod thereafter needs no game files or downloads.
"""
import csv
from pathlib import Path
import sys
import xml.etree.ElementTree as ET

INDEX = Path(__file__).parent / "src/death_fragments.csv"
HUMANS = {"1578932418", "-116224680"}
COMMON = ("mn_fragment_guid", "actor_class_hash", "timestamp", "l_man_id", "r_man_id")
REACTION = ("hit_direction", "hit_type", "speed_tag", "stance_tag")
ACTION = ("actor_start_stance_id", "actor_start_stance_by_id",
          "actor_start_stance_on_id", "actor_end_stance_id")


def refresh(directory):
    def read(name):
        return ET.parse(directory / f"{name}.xml").getroot().find(name + "s")

    hits, actions = read("hit_reaction"), read("actor_anim_action")
    if hits.get("version") != "2" or actions.get("version") != "2":
        raise ValueError("Check table formats before updating")
    targets = {}
    for hit in hits:
        if (hit.get("actor_class_hash") in HUMANS and hit.get("player") == "false"
                and hit.get("mounted") == "false" and hit.get("is_carryCorpse") == "false"
                and hit.get("mn_fragment_id") == "HitDeath" and hit.get("hitreaction_type_id") == "5"):
            guid = hit.attrib["mn_fragment_guid"]
            if guid in targets:
                raise ValueError(f"Duplicate death fragment {guid}")
            targets[guid] = hit
    rows = []
    for action in actions:
        hit = targets.get(action.get("mn_fragment_guid"))
        if hit is None:
            continue
        if any(action.get(k) != hit.get(k) for k in COMMON + ("player", "mounted", "mn_fragment_id", "mn_tags")):
            raise ValueError("Hit and animation selectors disagree")
        rows.append({**{k: hit.attrib[k] for k in COMMON + REACTION},
                     **{k: action.attrib[k] for k in ACTION}})
    if not rows or len(rows) != len(targets) or len({r["mn_fragment_guid"] for r in rows}) != len(rows):
        raise ValueError("Expected one animation per death fragment")
    with INDEX.open("w", newline="", encoding="ascii") as out:
        writer = csv.DictWriter(out, COMMON + REACTION + ACTION, lineterminator="\n")
        writer.writeheader()
        writer.writerows(sorted(rows, key=lambda row: row["mn_fragment_guid"]))


def patch(table, rows):
    root = ET.Element("database", name="barbora", **{
        "xmlns:xsi": "http://www.w3.org/2001/XMLSchema-instance",
        "xsi:noNamespaceSchemaLocation": "../database.xsd",
    })
    container = ET.SubElement(root, table + "s", version="2")
    for row in rows:
        # Keep the lookup key and the original selection conditions. Only
        # playback switches to the zero-duration native ragdoll option.
        fields = COMMON + (REACTION if table == "hit_reaction" else ACTION)
        values = {k: row[k] for k in fields}
        values.update(actor_action_type_id="28", actor_action_type_id_request="-1",
                      animation_duration="0", hasAlignProcclip="false", isfullbody="true",
                      isOneShot="true", mn_fragment_id="HitDeath", mn_option_index="0",
                      mn_tags="ragdoll", mounted="false", player="false")
        if table == "hit_reaction":
            # 5 selects lethal events. Type 1 would also change nonlethal hits.
            values.update(actor_state_id="-1", animation_id="0", body_part_id="-1",
                          damage_type="0", hasRagdoll="true", hitreaction_type_id="5",
                          is_carryCorpse="false", move_direction="0;0;0")
        else:
            values.update(action_urgency="0", actor_end_stance_side_id="0",
                          allow_torch="false", close_visor="false", fade_in="0",
                          has_camera_bone_animated="false", is_blendspace="false",
                          l_pick_man_id="-1", r_pick_man_id="-1", start_in_idle="false",
                          relative_movement="0;0;0;0;0;0;1", use_unprecise_position="false")
            for key in ("init_align0", "init_align1", "init_sec_align0", "init_sec_align1"):
                values[key] = "0;0;0;0;0;0;0"
        ET.SubElement(container, table, dict(sorted(values.items())))
    ET.indent(root)
    return ET.tostring(root, encoding="us-ascii", xml_declaration=True)


def patches(modid):
    with INDEX.open(encoding="ascii", newline="") as src:
        rows = list(csv.DictReader(src))
    return {f"Libs/Tables/action/{table}__{modid}.xml": patch(table, rows)
            for table in ("hit_reaction", "actor_anim_action")}


if __name__ == "__main__":
    refresh(Path(sys.argv[1]))
