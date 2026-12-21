<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:message terminate="yes" inside xsl:try: the error is caught, the
     message is err:value; error-code with a prefix, as an EQName, without
     a prefix, in the namespace of the W3C codes and not a QName -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:err="http://www.w3.org/2005/xqt-errors" xmlns:my="urn:my" exclude-result-prefixes="#all">
  <xsl:template name="code">
    <xsl:param name="code"/>
    <xsl:try>
      <xsl:message terminate="yes" error-code="{$code}">stop</xsl:message>
      <xsl:catch>
        <code ns="{namespace-uri-from-QName($err:code)}" local="{local-name-from-QName($err:code)}"/>
      </xsl:catch>
    </xsl:try>
  </xsl:template>
  <xsl:template match="/">
    <out>
      <xsl:try>
        <xsl:message terminate="yes"><test>Take me to your leader<xsl:comment>REALLY</xsl:comment></test></xsl:message>
        <xsl:catch>
          <code ns="{namespace-uri-from-QName($err:code)}" local="{local-name-from-QName($err:code)}"/>
          <value><xsl:copy-of select="$err:value"/></value>
        </xsl:catch>
      </xsl:try>
      <xsl:try>
        <xsl:message terminate="yes" error-code="my:stop">stop</xsl:message>
        <xsl:catch errors="my:stop" select="'my:stop caught'"/>
      </xsl:try>
      <xsl:call-template name="code"><xsl:with-param name="code" select="'Q{urn:other}E'"/></xsl:call-template>
      <xsl:call-template name="code"><xsl:with-param name="code" select="'plain'"/></xsl:call-template>
      <xsl:call-template name="code"><xsl:with-param name="code" select="'Q{http://www.w3.org/2005/xqt-errors}XTDE1420'"/></xsl:call-template>
      <xsl:call-template name="code"><xsl:with-param name="code" select="'1bad'"/></xsl:call-template>
      <xsl:call-template name="code"><xsl:with-param name="code" select="'undeclared:E'"/></xsl:call-template>
    </out>
  </xsl:template>
</xsl:stylesheet>
