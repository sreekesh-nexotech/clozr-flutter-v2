# Notification tap-to-open: frontend integration

Tapping a notification should open the record it is about. For example, when
someone @mentions you in a note on a CRM task, tapping the notification opens
that task. Every notification (inbox list, inbox detail, and mobile push) now
carries an `action` that says where to go.

The full inbox API (filters, pin, snooze, bulk actions) is in
[push-notifications.md](push-notifications.md). This page covers only what a
client needs for tap-to-open.

## The `action` object

```json
"action": {
  "resource": "crm_task",
  "id": "8d0c2f1e-5b7a-4c1d-9e3f-0a1b2c3d4e5f",
  "api_url": "/api/v1/crm/tasks/8d0c2f1e-5b7a-4c1d-9e3f-0a1b2c3d4e5f/",
  "context": { "note_id": "41ab9c07-2d6e-4f8a-b1c3-d5e7f9a1b2c3", "is_followup": false }
}
```

| Field | Type | Meaning |
|---|---|---|
| `resource` | string | What to open. Each client maps it to its own screen (table below). |
| `id` | UUID string or `null` | The record's id. `null` for a page action. |
| `api_url` | string or `null` | The record's detail endpoint, if you want to load it directly. `null` for a page action. |
| `context` | object | Optional extras (table below). Always an object, possibly `{}`. |

`action` is `null` when there is nowhere to open. Notifications created before
this release are like that, because no record id was stored for them. On a
`null` action, the tap only marks the notification read.

### `resource` → screen

| `resource` | Web route (Clozr web app) | `api_url` |
|---|---|---|
| `lead` | `/leads/{id}` | `/api/v1/crm/leads/{id}/` |
| `customer` | `/customers/{id}` | `/api/v1/crm/customers/{id}/` |
| `crm_task` | `/tasks/{id}`, or `/follow-ups/{id}` when `context.is_followup` is `true` | `/api/v1/crm/tasks/{id}/` |
| `issue` | `/helpdesk/tickets/{id}` | `/api/v1/crm/issues/{id}/` |
| `call_log` | no web screen yet: the tap only marks read | `/api/v1/crm/call-logs/{id}/` |
| `project` | `/operations/projects/{id}` | `/api/v1/projects/projects/{id}/` |
| `project_task` | `/operations/tasks/{id}` | `/api/v1/projects/tasks/{id}/` |
| `quotation` | `/quotes/{id}` | `/api/v1/quotations/quotations/{id}/` |
| `lms_enrollment` | `/training/watch/{id}` (the learner's course) | `/api/v1/lms/my-courses/{id}/` |
| `lms_course` | `/training/courses/{id}` (course admin) | `/api/v1/lms/courses/{id}/` |
| `approval` | `/approvals?open={id}` (opens the request drawer) | `/api/v1/approvals/{id}/` |
| `user` | `/people/members/{id}` | `/api/v1/management/users/{id}/` |

**Page actions** are for notifications that are not about one record. `id` and `api_url` are `null`:

| `resource` | Sent for | Web route |
|---|---|---|
| `billing` | payment, dunning, licence and trial events | `/billing` |
| `account_security` | `PasswordChanged` | `/settings` |
| `org_backup` | org backup / restore operations | `/settings` |
| `goals_rewards` | reward events | `/goals-rewards/my-progress` |

Treat an unknown `resource` the same as `null`: mark read and stay put. New
resources may be added later.

### `context` keys

Each key is present only when it applies.

| Key | Set on |
|---|---|
| `note_id` | Note mention, note reply and note-added notifications. Use it to scroll to or highlight the note on the record. |
| `parent_note_id` | Note replies: the top note of the thread |
| `is_followup` | `crm_task`: `true` for a follow-up |
| `project_id` | `project_task`: the task's project |
| `lead_id` | `LeadConverted`, which opens the new customer: the lead it came from |
| `record_content_type_id`, `record_id` | `approval`: the record being approved |
| `course_id` / `enrollment_id` | LMS notifications |
| `lifecycle_instance_id`, `stage_instance_id` | Lifecycle step notifications, which open the lead or customer |
| `due_date_change_id` | `DueDateChangeDecided`, which opens the task |
| `project_update_id` | `ProjectUpdateFiled`, which opens the project |

## Recommended tap flow

1. Mark the notification read (endpoint 3). The detail endpoint (2) also marks it read, but the list row already has everything you need.
2. Turn `action` into a screen using the tables above. If there is no screen, stop.
3. Close the notification panel and navigate. The record screen loads its own data. Use `api_url` only if your client loads records by URL.

---

## Endpoints

### 1. List inbox

- **Name / purpose:** The user's notification inbox. Each row now includes `action`.
- **Method + path:** `GET /api/v1/crm/notifications/`
- **Headers:**
  - `Authorization: Bearer <access token>` (required; the token carries `organization_id`)
  - CSRF: not needed (JWT bearer auth, no session cookie)
  - `Content-Type`: not needed (no body)
- **Path / query params:**

  | Param | Example | Meaning |
  |---|---|---|
  | `page` | `2` | Page number (default `1`) |
  | `page_size` | `50` | Rows per page (default `100`, max `200`) |
  | `status` / `status__in` | `unread` | `read`, `unread`, `pinned`, `snoozed` |
  | `category` / `category__in` | `crm` | `crm`, `pmo`, `lms`, `system`, `billing` |
  | `type` / `type__in` | `NoteMention` | Exact event type |
  | `is_read` | `false` | Read flag |

- **Request body:** none.
- **Success response:** `200 OK`

  ```json
  {
    "count": 57,
    "next": "https://<host>/api/v1/crm/notifications/?page=3&page_size=50",
    "previous": "https://<host>/api/v1/crm/notifications/?page_size=50",
    "results": [
      {
        "crm_notification_id": "3fa85f64-5717-4562-b3fc-2c963f66afa6",
        "type": "NoteMention",
        "category": "crm",
        "organization": "b2c1d0e9-8f7a-4b6c-9d5e-1f2a3b4c5d6e",
        "from_user": "c7d8e9f0-1a2b-4c3d-8e4f-5a6b7c8d9e0f",
        "from_user_name": "Jane Smith",
        "to_user": "d1e2f3a4-b5c6-4d7e-8f9a-0b1c2d3e4f5a",
        "notification_text": "Jane Smith mentioned you in a note",
        "message": "<p>Jane Smith mentioned you in a note</p>",
        "read": false,
        "snooze_until": null,
        "pinned_at": null,
        "is_pinned": false,
        "status": "unread",
        "comment": "",
        "created_at": "2026-11-11T09:12:00Z",
        "updated_at": "2026-11-11T09:12:00Z",
        "action": {
          "resource": "crm_task",
          "id": "8d0c2f1e-5b7a-4c1d-9e3f-0a1b2c3d4e5f",
          "api_url": "/api/v1/crm/tasks/8d0c2f1e-5b7a-4c1d-9e3f-0a1b2c3d4e5f/",
          "context": { "note_id": "41ab9c07-2d6e-4f8a-b1c3-d5e7f9a1b2c3", "is_followup": false }
        }
      },
      {
        "crm_notification_id": "9b8a7c6d-5e4f-4a3b-8c2d-1e0f9a8b7c6d",
        "type": "PaymentFailed",
        "category": "billing",
        "notification_text": "Your payment could not be processed",
        "read": true,
        "status": "read",
        "created_at": "2026-11-10T18:40:00Z",
        "action": { "resource": "billing", "id": null, "api_url": null, "context": {} }
      },
      {
        "crm_notification_id": "1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d",
        "type": "LeadAssigned",
        "category": "crm",
        "notification_text": "You have been assigned lead LEAD-00042",
        "read": true,
        "status": "read",
        "created_at": "2026-10-02T07:55:00Z",
        "action": null
      }
    ]
  }
  ```

  The second and third rows are trimmed to the relevant fields. The third is an older row with `action: null`.

- **Error responses:**

  | Code | When | Body |
  |---|---|---|
  | `401` | Missing, invalid or expired token | `{"code": 401, "message": "Given token not valid for any token type"}` |
  | `403` | Organization inactive, or subscription mandate not verified | `{"code": 403, "message": "<reason>"}` |

- **Pagination:** page-number. `count`, `next` and `previous` are at the top level, with rows in `results`. Pinned rows come first, then newest first. Snoozed rows are hidden unless you filter `status=snoozed`.

### 2. Notification detail

- **Name / purpose:** One notification with its extra detail fields. It includes the same `action`. **Calling it marks the notification read.**
- **Method + path:** `GET /api/v1/crm/notifications/{crm_notification_id}/`
- **Headers:** `Authorization: Bearer <access token>`. No CSRF, no body.
- **Path / query params:** `crm_notification_id` (UUID, from the list row).
- **Request body:** none.
- **Success response:** `200 OK`. It has every list field, plus `from_user_email`, `notification_source_content_type`, `source_content_type`, `created_by` and `updated_by`.

  ```json
  {
    "crm_notification_id": "3fa85f64-5717-4562-b3fc-2c963f66afa6",
    "type": "NoteMention",
    "category": "crm",
    "from_user_name": "Jane Smith",
    "from_user_email": "jane@example.com",
    "notification_text": "Jane Smith mentioned you in a note",
    "read": true,
    "status": "read",
    "source_content_type": { "app_label": "crm", "model": "task" },
    "created_at": "2026-11-11T09:12:00Z",
    "action": {
      "resource": "crm_task",
      "id": "8d0c2f1e-5b7a-4c1d-9e3f-0a1b2c3d4e5f",
      "api_url": "/api/v1/crm/tasks/8d0c2f1e-5b7a-4c1d-9e3f-0a1b2c3d4e5f/",
      "context": { "note_id": "41ab9c07-2d6e-4f8a-b1c3-d5e7f9a1b2c3", "is_followup": false }
    }
  }
  ```

  Trimmed. `source_content_type` now names the record to open (the task), not the note.

- **Error responses:**

  | Code | When | Body |
  |---|---|---|
  | `401` | Bad or missing token | `{"code": 401, "message": "Authentication credentials were not provided."}` |
  | `404` | Unknown id, or the notification belongs to another user | `{"code": 404, "message": "No CRMNotification matches the given query."}` |

- **Pagination:** none.

### 3. Mark one notification read (call on tap)

- **Name / purpose:** Mark the tapped notification read before navigating. This endpoint is unchanged; it is listed because it is part of the tap flow.
- **Method + path:** `POST /api/v1/crm/notifications/{crm_notification_id}/mark-read/`
- **Headers:** `Authorization: Bearer <access token>`. No CSRF. `Content-Type` is not needed (empty body).
- **Path / query params:** `crm_notification_id` (UUID).
- **Request body:** none.
- **Success response:** `200 OK`

  ```json
  { "detail": "Notification marked as read." }
  ```

- **Error responses:** `401` and `404`, with the same bodies as endpoint 2.
- **Pagination:** none.

### 4. Open the target record (`action.api_url`)

- **Name / purpose:** Load the record the notification points at. These are the modules' existing detail endpoints; nothing about them changed.
- **Method + path:** `GET {action.api_url}`, e.g. `GET /api/v1/crm/tasks/8d0c2f1e-5b7a-4c1d-9e3f-0a1b2c3d4e5f/`
- **Headers:** `Authorization: Bearer <access token>`.
- **Path / query params:** already embedded in `api_url`.
- **Request body:** none.
- **Success response:** `200 OK` with that module's normal detail payload (lead, task, project, ...).
- **Error responses:**

  | Code | When | Body |
  |---|---|---|
  | `403` | The user can no longer see this record (role or visibility changed after the notification was sent) | `{"code": 403, "message": "You do not have permission to perform this action."}` |
  | `404` | The record was deleted after the notification was sent | `{"code": 404, "message": "Not found."}` |

  Handle both gracefully, e.g. a toast saying "This item is no longer available".
- **Pagination:** none.

### 5. Push notification payload (FCM, mobile)

- **Name / purpose:** The same tap target, delivered in the push so the app can deep-link from the system tray.
- **Method + path:** none. This is an FCM data message sent to the registered device token.
- **Headers:** none.
- **Path / query params:** none.
- **Payload (`data`)**: FCM data values are always strings.

  ```json
  {
    "notification_id": "3fa85f64-5717-4562-b3fc-2c963f66afa6",
    "type": "NoteMention",
    "resource": "crm_task",
    "id": "8d0c2f1e-5b7a-4c1d-9e3f-0a1b2c3d4e5f",
    "api_url": "/api/v1/crm/tasks/8d0c2f1e-5b7a-4c1d-9e3f-0a1b2c3d4e5f/",
    "context": "{\"note_id\": \"41ab9c07-2d6e-4f8a-b1c3-d5e7f9a1b2c3\", \"is_followup\": false}"
  }
  ```

  - `context` is a JSON-encoded string. Parse it with `JSON.parse` / `jsonDecode`.
  - `resource`, `id` and `api_url` are `""` when absent, e.g. a page action has `id: ""`.
  - When there is no action at all, the four keys are missing.
  - If the user turned off in-app notifications but kept push, the push has **no `notification_id`**, because no inbox row exists. It still carries `type` and the action keys. Navigate the same way, and skip the mark-read call.
- **Errors:** none on the client side.
- **Pagination:** none.
