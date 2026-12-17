package com.akszy.jwgl.ui.login

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import com.akszy.jwgl.R
import com.akszy.jwgl.ui.components.WebCASLoginDialog
import com.akszy.jwgl.viewmodel.AuthUiState

@Composable
fun LoginScreen(
    state: AuthUiState,
    onUsernameChange: (String) -> Unit,
    onPasswordChange: (String) -> Unit,
    onCaptchaChange: (String) -> Unit,
    onRememberChange: (Boolean) -> Unit,
    onRefreshCaptcha: () -> Unit,
    onLogin: () -> Unit,
    onFillSaved: (String) -> Unit,
    onForgetSaved: (String) -> Unit,
    onWebLoginSuccess: (Map<String, String>) -> Unit
) {
    var showPassword by remember { mutableStateOf(false) }
    var enlargeCaptcha by remember { mutableStateOf(false) }
    var showSavedMenu by remember { mutableStateOf(false) }
    var showWebLogin by remember { mutableStateOf(false) }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(
                Brush.verticalGradient(
                    listOf(
                        MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.45f),
                        MaterialTheme.colorScheme.background
                    )
                )
            )
            .windowInsetsPadding(WindowInsets.safeDrawing)
    ) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 24.dp, vertical = 20.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center
        ) {
            Surface(
                modifier = Modifier.size(84.dp),
                shape = CircleShape,
                shadowElevation = 4.dp,
                color = MaterialTheme.colorScheme.surface
            ) {
                Image(
                    painter = painterResource(R.drawable.school_crest),
                    contentDescription = "校徽",
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.fillMaxSize().padding(4.dp).clip(CircleShape)
                )
            }

            Spacer(Modifier.height(14.dp))
            Text("阿克苏教务", style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
            Text(
                "统一身份认证 · 教务 / OA / 智慧学工",
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )

            Spacer(Modifier.height(22.dp))

            ElevatedCard(
                modifier = Modifier.fillMaxWidth().widthIn(max = 440.dp),
                shape = RoundedCornerShape(24.dp)
            ) {
                Column(modifier = Modifier.padding(20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    OutlinedTextField(
                        value = state.username,
                        onValueChange = onUsernameChange,
                        label = { Text("工号 / 学号") },
                        leadingIcon = { Icon(Icons.Rounded.Person, null) },
                        singleLine = true,
                        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Next),
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(14.dp)
                    )

                    OutlinedTextField(
                        value = state.password,
                        onValueChange = onPasswordChange,
                        label = { Text("统一认证密码") },
                        leadingIcon = { Icon(Icons.Rounded.Lock, null) },
                        trailingIcon = {
                            IconButton(onClick = { showPassword = !showPassword }) {
                                Icon(
                                    if (showPassword) Icons.Rounded.VisibilityOff else Icons.Rounded.Visibility,
                                    contentDescription = "显示密码"
                                )
                            }
                        },
                        visualTransformation = if (showPassword) VisualTransformation.None else PasswordVisualTransformation(),
                        singleLine = true,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, imeAction = ImeAction.Next),
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(14.dp)
                    )

                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        OutlinedTextField(
                            value = state.captchaCode,
                            onValueChange = onCaptchaChange,
                            label = { Text("验证码") },
                            leadingIcon = { Icon(Icons.Rounded.VerifiedUser, null) },
                            singleLine = true,
                            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
                            keyboardActions = KeyboardActions(onDone = { onLogin() }),
                            modifier = Modifier.weight(1f),
                            shape = RoundedCornerShape(14.dp)
                        )

                        Surface(
                            shape = RoundedCornerShape(12.dp),
                            tonalElevation = 2.dp,
                            modifier = Modifier
                                .height(54.dp)
                                .width(118.dp)
                                .clickable { onRefreshCaptcha() }
                        ) {
                            Box(contentAlignment = Alignment.Center) {
                                val bmp = state.captchaBitmap
                                if (bmp != null) {
                                    Image(
                                        bitmap = bmp.asImageBitmap(),
                                        contentDescription = "点击刷新验证码",
                                        contentScale = ContentScale.FillBounds,
                                        modifier = Modifier.fillMaxSize()
                                    )
                                } else {
                                    CircularProgressIndicator(modifier = Modifier.size(20.dp), strokeWidth = 2.dp)
                                }
                            }
                        }

                        if (state.captchaBitmap != null) {
                            IconButton(onClick = { enlargeCaptcha = true }) {
                                Icon(Icons.Rounded.ZoomIn, contentDescription = "放大验证码")
                            }
                        }
                    }

                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(10.dp))
                            .clickable { onRememberChange(!state.remember) }
                            .padding(vertical = 2.dp)
                    ) {
                        Checkbox(checked = state.remember, onCheckedChange = onRememberChange)
                        Column {
                            Text("记住账号与密码", style = MaterialTheme.typography.bodyMedium)
                            Text(
                                "通过 Android KeyStore AES-GCM 加密保存在本机沙盒",
                                style = MaterialTheme.typography.labelSmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant
                            )
                        }
                    }

                    if (state.message.isNotEmpty()) {
                        val isInfo = state.message.contains("已填") || state.message.contains("正在")
                        Surface(
                            color = if (isInfo) MaterialTheme.colorScheme.primaryContainer
                            else MaterialTheme.colorScheme.errorContainer,
                            shape = RoundedCornerShape(12.dp),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Row(
                                modifier = Modifier.padding(12.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Icon(
                                    if (isInfo) Icons.Rounded.Info else Icons.Rounded.Warning,
                                    contentDescription = null,
                                    tint = if (isInfo) MaterialTheme.colorScheme.onPrimaryContainer
                                    else MaterialTheme.colorScheme.onErrorContainer,
                                    modifier = Modifier.size(18.dp)
                                )
                                Text(
                                    state.message,
                                    style = MaterialTheme.typography.bodySmall,
                                    color = if (isInfo) MaterialTheme.colorScheme.onPrimaryContainer
                                    else MaterialTheme.colorScheme.onErrorContainer
                                )
                            }
                        }
                    }

                    Button(
                        onClick = onLogin,
                        enabled = !state.busy && state.captchaBitmap != null,
                        modifier = Modifier.fillMaxWidth().height(50.dp),
                        shape = RoundedCornerShape(25.dp)
                    ) {
                        if (state.busy) {
                            CircularProgressIndicator(
                                modifier = Modifier.size(18.dp),
                                strokeWidth = 2.dp,
                                color = MaterialTheme.colorScheme.onPrimary
                            )
                            Spacer(Modifier.width(8.dp))
                        }
                        Text(if (state.busy) "正在登录…" else "登 录", fontWeight = FontWeight.SemiBold)
                    }

                    if (state.savedUsernames.isNotEmpty()) {
                        Box(modifier = Modifier.fillMaxWidth()) {
                            OutlinedButton(
                                onClick = { showSavedMenu = true },
                                modifier = Modifier.fillMaxWidth().height(44.dp),
                                shape = RoundedCornerShape(22.dp)
                            ) {
                                Icon(Icons.Rounded.Key, null, modifier = Modifier.size(18.dp))
                                Spacer(Modifier.width(8.dp))
                                Text("快速填充已保存账号")
                            }
                            DropdownMenu(expanded = showSavedMenu, onDismissRequest = { showSavedMenu = false }) {
                                state.savedUsernames.forEach { user ->
                                    DropdownMenuItem(
                                        text = { Text(user) },
                                        leadingIcon = { Icon(Icons.Rounded.Person, null) },
                                        trailingIcon = {
                                            IconButton(onClick = {
                                                onForgetSaved(user)
                                                showSavedMenu = false
                                            }) {
                                                Icon(Icons.Rounded.DeleteOutline, contentDescription = "删除")
                                            }
                                        },
                                        onClick = {
                                            onFillSaved(user)
                                            showSavedMenu = false
                                        }
                                    )
                                }
                            }
                        }
                    }

                    OutlinedButton(
                        onClick = { showWebLogin = true },
                        modifier = Modifier.fillMaxWidth().height(44.dp),
                        shape = RoundedCornerShape(22.dp)
                    ) {
                        Icon(Icons.Rounded.Language, null, modifier = Modifier.size(18.dp))
                        Spacer(Modifier.width(8.dp))
                        Text("使用内置网页登录")
                    }
                }
            }
        }
    }

    if (enlargeCaptcha && state.captchaBitmap != null) {
        Dialog(onDismissRequest = { enlargeCaptcha = false }) {
            Card(shape = RoundedCornerShape(20.dp)) {
                Column(modifier = Modifier.padding(20.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                    Text("点击图片换一张", style = MaterialTheme.typography.titleSmall)
                    Spacer(Modifier.height(12.dp))
                    Image(
                        bitmap = state.captchaBitmap.asImageBitmap(),
                        contentDescription = "放大验证码",
                        contentScale = ContentScale.FillWidth,
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(92.dp)
                            .clip(RoundedCornerShape(12.dp))
                            .clickable { onRefreshCaptcha() }
                    )
                    Spacer(Modifier.height(12.dp))
                    TextButton(onClick = { enlargeCaptcha = false }) { Text("关闭") }
                }
            }
        }
    }

    if (showWebLogin) {
        WebCASLoginDialog(
            onSuccess = { cookies ->
                showWebLogin = false
                onWebLoginSuccess(cookies)
            },
            onDismiss = { showWebLogin = false }
        )
    }
}
