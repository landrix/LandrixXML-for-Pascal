<?xml version="1.0" encoding="UTF-8"?>
<!-- raw text below a document node that xsl:copy, on-no-match="shallow-copy"
     or xsl:document adds to the result stays raw, also through xsl:try and
     xsl:where-populated and in nested document nodes; in a variable it is
     ordinary text -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:f="urn:f" exclude-result-prefixes="f">
  <xsl:mode name="s" on-no-match="shallow-copy"/>
  <xsl:variable name="d"><doc a="1"><t>&lt;1&gt;</t>x</doc></xsl:variable>
  <xsl:template match="t" mode="s"><xsl:call-template name="r"/></xsl:template>
  <xsl:template name="r">&lt;<xsl:text disable-output-escaping="yes">&lt;b/&gt;</xsl:text>&lt;<xsl:text
    disable-output-escaping="yes">&lt;c/&gt;</xsl:text></xsl:template>
  <xsl:function name="f:raw">
    <xsl:text disable-output-escaping="yes">&lt;f/&gt;</xsl:text>
  </xsl:function>
  <xsl:template name="content">
    <xsl:call-template name="r"/>
    <e><xsl:call-template name="r"/></e>
  </xsl:template>
  <xsl:template match="/">
    <out>
      <a><xsl:for-each select="$d"><xsl:copy><xsl:call-template name="content"/></xsl:copy></xsl:for-each></a>
      <b><xsl:apply-templates select="$d" mode="s"/></b>
      <c><xsl:document>x<xsl:call-template name="content"/></xsl:document></c>
      <d><xsl:document>x<xsl:for-each select="$d"><xsl:copy>y<xsl:call-template name="content"/></xsl:copy></xsl:for-each>
        <xsl:call-template name="r"/></xsl:document></d>
      <e><xsl:document><xsl:sequence select="f:raw()"/><xsl:copy-of select="f:raw()"/></xsl:document></e>
      <f>
        <xsl:try>
          <xsl:document><xsl:call-template name="content"/></xsl:document>
          <xsl:catch/>
        </xsl:try>
        <xsl:where-populated>
          <xsl:document><xsl:call-template name="content"/></xsl:document>
        </xsl:where-populated>
      </f>
      <g>
        <xsl:variable name="v">
          <xsl:document><xsl:call-template name="content"/></xsl:document>
          <xsl:apply-templates select="$d" mode="s"/>
        </xsl:variable>
        <xsl:sequence select="$v"/>|<xsl:copy-of select="$v"/>
      </g>
    </out>
  </xsl:template>
</xsl:stylesheet>
