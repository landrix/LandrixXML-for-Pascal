<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:context-item (XSLT 3.0): a required type the context item
     matches, use="optional" with and without a context item, use="absent"
     (the context item is not seen), a template rule with use="required",
     white space before xsl:context-item and xsl:param under
     xml:space="preserve" -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" exclude-result-prefixes="#all">
  <xsl:template name="int">
    <xsl:context-item as="xs:integer"/>
    <i><xsl:value-of select=". * 2"/></i>
  </xsl:template>
  <xsl:template name="opt">
    <xsl:context-item use="optional"/>
    <xsl:try>
      <o>focus <xsl:value-of select="name(.)"/></o>
      <xsl:catch errors="*:XPDY0002"><o>none</o></xsl:catch>
    </xsl:try>
  </xsl:template>
  <xsl:template name="absent">
    <xsl:context-item use="absent"/>
    <xsl:param name="p" select="'default'"/>
    <a><xsl:value-of select="$p"/></a>
  </xsl:template>
  <xsl:template name="elem">
    <xsl:context-item as="element(doc)" use="required"/>
    <e><xsl:value-of select="name()"/></e>
  </xsl:template>
  <xsl:template name="ws" xml:space="preserve">  <xsl:context-item as="document-node()"/>  <xsl:param name="q" select="1"/>[<xsl:value-of select="$q"/>]</xsl:template>
  <xsl:function name="f:call-opt">
    <xsl:call-template name="opt"/>
  </xsl:function>
  <xsl:template match="doc">
    <xsl:context-item use="required"/>
    <xsl:call-template name="elem"/>
  </xsl:template>
  <xsl:template match="/">
    <out>
      <xsl:for-each select="1 to 3">
        <xsl:call-template name="int"/>
      </xsl:for-each>
      <xsl:call-template name="opt"/>
      <xsl:sequence select="f:call-opt()"/>
      <xsl:call-template name="absent">
        <xsl:with-param name="p" select="'given'"/>
      </xsl:call-template>
      <xsl:apply-templates/>
      <w><xsl:call-template name="ws"/></w>
    </out>
  </xsl:template>
</xsl:stylesheet>
