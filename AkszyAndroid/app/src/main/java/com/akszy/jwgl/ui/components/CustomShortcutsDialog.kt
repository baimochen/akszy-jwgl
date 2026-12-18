package com.akszy.jwgl.ui.components

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.akszy.jwgl.core.FuzzySearch
import com.akszy.jwgl.data.*

fun shortcutIcon(item: QuickShortcutItem): ImageVector = when (item.kind) {
    ShortcutTargetKind.TIMETABLE -> Icons.Rounded.CalendarMonth
    ShortcutTargetKind.LOOKUP -> Icons.Rounded.Search
    ShortcutTargetKind.OA_DEST, ShortcutTargetKind.OA_ENTRY -> Icons.Rounded.Work
    ShortcutTargetKind.XG_DEST, ShortcutTargetKind.XG_APP -> Icons.Rounded.School
    ShortcutTargetKind.ACADEMIC_PATH -> when {
        item.title.contains("调课") -> Icons.Rounded.SwapHoriz
        item.title.contains("周历") -> Icons.Rounded.EventNote
        item.title.contains("考勤") -> Icons.Rounded.Verified
        item.title.contains("成绩") -> Icons.Rounded.Assessment
        item.title.contains("教室") -> Icons.Rounded.MeetingRoom
        item.title.contains("密码") -> Icons.Rounded.Key
        else -> Icons.Rounded.Widgets
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun CustomShortcutsDialog(
    selected: List<QuickShortcutItem>,
    menuGroups: List<MenuGroup>,
    xgCategories: List<XGAppCategory>,
    onSave: (List<QuickShortcutItem>) -> Unit,
    onResetDefaults: () -> Unit,
    onDismiss: () -> Unit
) {
    var draft by remember(selected) { mutableStateOf(selected) }
    var search by remember { mutableStateOf("") }
    val candidates = remember(menuGroups, xgCategories) {
        QuickShortcutCatalog.allCandidates(menuGroups, xgCategories)
    }
    val selectedIds = remember(draft) { draft.map { it.id }.toSet() }
    val filteredCandidates = remember(search, candidates) {
        if (search.isBlank()) candidates
        else candidates.filter { FuzzySearch.matches(search, listOf(it.title, it.category)) }
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Scaffold(
            modifier = Modifier.fillMaxSize(),
            topBar = {
                TopAppBar(
                    title = { Text("自定义常用功能 (${draft.size})", fontWeight = FontWeight.Bold) },
                    navigationIcon = {
                        IconButton(onClick = onDismiss) { Icon(Icons.Rounded.Close, "取消") }
                    },
                    actions = {
                        TextButton(onClick = {
                            draft = QuickShortcutCatalog.defaults
                            onResetDefaults()
                        }) { Text("恢复默认") }
                        Button(
                            onClick = {
                                onSave(draft)
                                onDismiss()
                            },
                            modifier = Modifier.padding(end = 8.dp)
                        ) { Text("保存") }
                    }
                )
            }
        ) { padding ->
            Column(modifier = Modifier.fillMaxSize().padding(padding)) {
                OutlinedTextField(
                    value = search,
                    onValueChange = { search = it },
                    placeholder = { Text("搜索功能…", maxLines = 1, softWrap = false, overflow = TextOverflow.Ellipsis) },
                    leadingIcon = { Icon(Icons.Rounded.Search, null) },
                    singleLine = true,
                    shape = RoundedCornerShape(14.dp),
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp)
                )

                LazyColumn(
                    modifier = Modifier.fillMaxSize(),
                    contentPadding = PaddingValues(16.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    if (search.isBlank()) {
                        item {
                            Text(
                                "已选入口 (${draft.size} 项)",
                                style = MaterialTheme.typography.labelMedium,
                                color = MaterialTheme.colorScheme.primary,
                                fontWeight = FontWeight.Bold
                            )
                        }
                        if (draft.isEmpty()) {
                            item {
                                Text(
                                    "当前未添加任何常用入口，请从下方挑选添加",
                                    style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    modifier = Modifier.padding(vertical = 8.dp)
                                )
                            }
                        } else {
                            itemsIndexed(draft, key = { _, it -> "sel-${it.id}" }) { idx, item ->
                                OutlinedCard(shape = RoundedCornerShape(12.dp), modifier = Modifier.fillMaxWidth()) {
                                    Row(
                                        modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                                    ) {
                                        Icon(shortcutIcon(item), null, tint = Color(item.tintHex), modifier = Modifier.size(18.dp))
                                        Column(modifier = Modifier.weight(1f)) {
                                            Text(item.title, fontWeight = FontWeight.Medium)
                                            Text(item.category, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                        }
                                        if (idx > 0) {
                                            IconButton(
                                                onClick = {
                                                    val mut = draft.toMutableList()
                                                    mut.add(idx - 1, mut.removeAt(idx))
                                                    draft = mut
                                                },
                                                modifier = Modifier.size(30.dp)
                                            ) { Icon(Icons.Rounded.KeyboardArrowUp, "上移", modifier = Modifier.size(18.dp)) }
                                        }
                                        if (idx < draft.lastIndex) {
                                            IconButton(
                                                onClick = {
                                                    val mut = draft.toMutableList()
                                                    mut.add(idx + 1, mut.removeAt(idx))
                                                    draft = mut
                                                },
                                                modifier = Modifier.size(30.dp)
                                            ) { Icon(Icons.Rounded.KeyboardArrowDown, "下移", modifier = Modifier.size(18.dp)) }
                                        }
                                        IconButton(
                                            onClick = { draft = draft.filterNot { it.id == item.id } },
                                            modifier = Modifier.size(30.dp)
                                        ) {
                                            Icon(Icons.Rounded.RemoveCircleOutline, "移除", tint = MaterialTheme.colorScheme.error, modifier = Modifier.size(18.dp))
                                        }
                                    }
                                }
                            }
                        }
                        item { HorizontalDivider(modifier = Modifier.padding(vertical = 6.dp)) }
                    }

                    item {
                        Text(
                            "全部可选功能 (${filteredCandidates.size})",
                            style = MaterialTheme.typography.labelMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            fontWeight = FontWeight.Bold
                        )
                    }

                    itemsIndexed(filteredCandidates, key = { _, it -> "cand-${it.id}" }) { _, item ->
                        val added = selectedIds.contains(item.id)
                        OutlinedCard(
                            onClick = {
                                draft = if (added) draft.filterNot { it.id == item.id } else draft + item
                            },
                            shape = RoundedCornerShape(12.dp),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 12.dp, vertical = 10.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(10.dp)
                            ) {
                                Icon(shortcutIcon(item), null, tint = Color(item.tintHex), modifier = Modifier.size(18.dp))
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(item.title, fontWeight = FontWeight.Medium)
                                    Text(item.category, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                }
                                Icon(
                                    if (added) Icons.Rounded.CheckCircle else Icons.Rounded.AddCircleOutline,
                                    contentDescription = if (added) "已添加" else "添加",
                                    tint = if (added) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}
