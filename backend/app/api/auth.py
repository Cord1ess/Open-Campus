"""Auth routes: login / logout / me.

Login takes the student's UCAM credentials, performs the UCAM login server-side,
stores the live session, and returns OUR JWT. The password is never stored.
"""
from __future__ import annotations

from fastapi import APIRouter, HTTPException, Request, Response, status
from pydantic import BaseModel, Field

from app.auth import session_store
from app.auth.deps import BearerToken, CurrentSession
from app.auth.login_guard import clean_student_id, login_attempt
from app.auth.rate_limit import client_ip
from app.schemas.student import HomeSummary
from app.ucam import head_start, login as ucam_login
from app.ucam.endpoints import home
from app.ucam.session import UcamLoginError

router = APIRouter(prefix="/auth", tags=["auth"])


class LoginRequest(BaseModel):
    # Bounded to limit abuse; never logged.
    student_id: str = Field(min_length=1, max_length=64)
    password: str = Field(min_length=1, max_length=256)
    # Set when the dashboard is what comes next: the answer then includes its first
    # part, and the rest is already being read when the app asks for it.
    preload: bool = False


class LoginResponse(BaseModel):
    token: str
    roll: str
    home: HomeSummary | None = None


class MeResponse(BaseModel):
    roll: str


@router.post("/prepare", status_code=status.HTTP_204_NO_CONTENT)
async def prepare() -> Response:
    """Someone is at the login screen: fetch UCAM's login page already."""
    await ucam_login.prepare()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


def _invalid() -> HTTPException:
    # Not kept in a variable of login(): an exception holds on to the frame it was
    # raised in, which would keep the password in memory until the next garbage
    # collection.
    return HTTPException(
        status.HTTP_401_UNAUTHORIZED, detail="Invalid student ID or password.")


@router.post("/login", response_model=LoginResponse)
async def login(body: LoginRequest, request: Request) -> LoginResponse:
    student_id = clean_student_id(body.student_id)
    if student_id is None:
        raise _invalid()
    try:
        async with login_attempt(student_id, client_ip(request)):
            session = await ucam_login.login(student_id, body.password)
    except UcamLoginError:
        raise _invalid()
    # Before there is a token: if this fails nobody could ever log the session out.
    try:
        summary = await home.get_home(session) if body.preload else None
    except BaseException:
        await session.aclose()
        raise
    token = await session_store.create_session(session)
    if body.preload:
        head_start.start(session)
    return LoginResponse(token=token, roll=session.roll, home=summary)


@router.post("/logout", status_code=status.HTTP_204_NO_CONTENT)
async def logout(token: BearerToken) -> Response:
    await session_store.destroy(token)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get("/me", response_model=MeResponse)
async def me(session: CurrentSession) -> MeResponse:
    return MeResponse(roll=session.roll)
