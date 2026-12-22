<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="xs f err">
<!-- xsl:merge-key attributes of two merge sources that count as the same:
     order="ascending" and none, the codepoint collation and none, the
     same value as a literal and as an attribute value template, white
     space around the value -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:param name="ascending" select="'ascending'"/>
<xsl:param name="codepoint" select="'http://www.w3.org/2005/xpath-functions/collation/codepoint'"/>
<xsl:param name="text" select="'text'"/>
<xsl:param name="upper" select="'upper-first'"/>
<xsl:template match="/">
<out>
<xsl:merge>
  <xsl:merge-source select="'A', 'b'"><xsl:merge-key select="." order="ascending"/></xsl:merge-source>
  <xsl:merge-source select="'A', 'b'"><xsl:merge-key select="."/></xsl:merge-source>
  <xsl:merge-action><order k="{current-merge-key()}" n="{current-merge-group()}"/></xsl:merge-action>
</xsl:merge>
<xsl:merge>
  <xsl:merge-source select="'A', 'b'"><xsl:merge-key select="." order="{$ascending}"/></xsl:merge-source>
  <xsl:merge-source select="'A', 'b'"><xsl:merge-key select="."/></xsl:merge-source>
  <xsl:merge-action><order-avt k="{current-merge-key()}" n="{current-merge-group()}"/></xsl:merge-action>
</xsl:merge>
<xsl:merge>
  <xsl:merge-source select="'A', 'b'"><xsl:merge-key select="." order=" ascending "/></xsl:merge-source>
  <xsl:merge-source select="'A', 'b'"><xsl:merge-key select="." order="ascending"/></xsl:merge-source>
  <xsl:merge-action><order-space k="{current-merge-key()}" n="{current-merge-group()}"/></xsl:merge-action>
</xsl:merge>
<xsl:merge>
  <xsl:merge-source select="'A', 'a', 'b'">
    <xsl:merge-key select="." collation="http://www.w3.org/2005/xpath-functions/collation/codepoint"/>
  </xsl:merge-source>
  <xsl:merge-source select="'A', 'b'"><xsl:merge-key select="."/></xsl:merge-source>
  <xsl:merge-action><collation k="{current-merge-key()}" n="{current-merge-group()}"/></xsl:merge-action>
</xsl:merge>
<xsl:merge>
  <xsl:merge-source select="'A', 'a', 'b'"><xsl:merge-key select="." collation="{$codepoint}"/></xsl:merge-source>
  <xsl:merge-source select="'A', 'b'"><xsl:merge-key select="."/></xsl:merge-source>
  <xsl:merge-action><collation-avt k="{current-merge-key()}" n="{current-merge-group()}"/></xsl:merge-action>
</xsl:merge>
<xsl:merge>
  <xsl:merge-source select="'A', 'b'"><xsl:merge-key select="." data-type="{$text}"/></xsl:merge-source>
  <xsl:merge-source select="'A', 'b'"><xsl:merge-key select="." data-type="text"/></xsl:merge-source>
  <xsl:merge-action><data-type k="{current-merge-key()}" n="{current-merge-group()}"/></xsl:merge-action>
</xsl:merge>
<xsl:merge>
  <xsl:merge-source select="'A', 'a', 'b'"><xsl:merge-key select="." case-order="upper-first"/></xsl:merge-source>
  <xsl:merge-source select="'A', 'b'"><xsl:merge-key select="." case-order="{$upper}"/></xsl:merge-source>
  <xsl:merge-action><case-order k="{current-merge-key()}" n="{current-merge-group()}"/></xsl:merge-action>
</xsl:merge>
</out>
</xsl:template>
</xsl:stylesheet>
