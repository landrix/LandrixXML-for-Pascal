<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:on-empty and xsl:on-non-empty (XSLT 3.0): vacuous items (empty
     text, an empty string in content, empty documents) do not count,
     attributes and empty comments do; xsl:on-non-empty before and after
     the content and more than once; inside attributes, comments, a
     variable with a type, a function, xsl:for-each and xsl:choose. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" exclude-result-prefixes="#all">
  <xsl:function name="f:labels" as="xs:string*">
    <xsl:param name="s" as="xs:string*"/>
    <xsl:sequence select="$s"/>
    <xsl:sequence select="''"/>
    <xsl:on-empty select="'none'"/>
  </xsl:function>
  <xsl:template match="/">
    <xsl:variable name="emptydoc"><xsl:sequence select="()"/></xsl:variable>
    <out>
      <t1><xsl:value-of select="''"/><xsl:sequence select="''"/><xsl:on-empty>empty</xsl:on-empty></t1>
      <t2><xsl:copy-of select="$emptydoc"/><xsl:value-of select="''"/><xsl:on-empty select="'documents'"/></t2>
      <t3><xsl:attribute name="a" select="''"/><xsl:on-empty>no</xsl:on-empty></t3>
      <t4><xsl:comment/><xsl:on-empty>no</xsl:on-empty></t4>
      <t5>
        <xsl:on-non-empty><head/></xsl:on-non-empty>
        <xsl:for-each select="doc/item">
          <i><xsl:value-of select="."/></i>
        </xsl:for-each>
        <xsl:on-non-empty select="'(' || count(doc/item) || ')'"/>
        <xsl:on-empty>nothing</xsl:on-empty>
      </t5>
      <t6>
        <xsl:on-non-empty><head/></xsl:on-non-empty>
        <xsl:for-each select="doc/none">
          <i/>
        </xsl:for-each>
        <xsl:on-non-empty><foot/></xsl:on-non-empty>
        <xsl:on-empty>nothing</xsl:on-empty>
      </t6>
      <t7>
        <xsl:on-non-empty><head/></xsl:on-non-empty>
        <xsl:value-of select="''"/>
        <xsl:on-non-empty><foot/></xsl:on-non-empty>
      </t7>
      <t8 b="{count(f:labels('x'))}">
        <xsl:attribute name="c">
          <xsl:value-of select="doc/none"/>
          <xsl:on-empty select="'attr'"/>
        </xsl:attribute>
        <xsl:comment>
          <xsl:sequence select="doc/none/string()"/>
          <xsl:on-empty select="'comment'"/>
        </xsl:comment>
      </t8>
      <t9>
        <xsl:variable name="v" as="item()*">
          <xsl:sequence select="doc/none"/>
          <xsl:on-empty select="'v1', 'v2'"/>
        </xsl:variable>
        <xsl:variable name="w" as="xs:string*">
          <xsl:sequence select="''"/>
          <xsl:sequence select="''"/>
        </xsl:variable>
        <xsl:value-of select="count($v), $v, count($w)" separator="|"/>
      </t9>
      <t10>
        <xsl:for-each select="doc/item">
          <xsl:choose>
            <xsl:when test=". = 'b'">
              <xsl:on-empty select="'when'"/>
            </xsl:when>
            <xsl:otherwise>
              <xsl:value-of select="."/>
              <xsl:on-empty select="'otherwise'"/>
            </xsl:otherwise>
          </xsl:choose>
        </xsl:for-each>
      </t10>
      <t11>
        <xsl:sequence select="0"/>
        <xsl:on-non-empty select="1"/>
        <xsl:sequence select="2"/>
        <xsl:on-non-empty select="3"/>
      </t11>
    </out>
  </xsl:template>
</xsl:stylesheet>
