<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="xs f err">
<!-- current-merge-group() and current-merge-key() as function items and in
     inline functions: a function item called in the xsl:merge-action
     gives the group or key (XTDE3490 for a wrong name), the body of an
     inline function has none (XTDE3480, XTDE3510) -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:template match="/">
<out>
<xsl:merge>
  <xsl:merge-source name="a" select="1, 2"><xsl:merge-key select="."/></xsl:merge-source>
  <xsl:merge-action>
    <xsl:variable name="group" select="current-merge-group#0"/>
    <xsl:variable name="inline" select="function() { current-merge-key() }"/>
    <g>
      <xsl:try><item><xsl:value-of select="$group()"/></item><xsl:catch><e><xsl:value-of select="$err:code"/></e></xsl:catch></xsl:try>
      <xsl:try><inline><xsl:value-of select="$inline()"/></inline><xsl:catch><e><xsl:value-of select="$err:code"/></e></xsl:catch></xsl:try>
      <xsl:try><map><xsl:value-of select="(1 to 2) ! current-merge-key()"/></map><xsl:catch><e><xsl:value-of select="$err:code"/></e></xsl:catch></xsl:try>
      <xsl:try><key><xsl:value-of select="current-merge-key#0()"/></key><xsl:catch><e><xsl:value-of select="$err:code"/></e></xsl:catch></xsl:try>
      <xsl:try><unknown><xsl:value-of select="let $h := current-merge-group#1 return $h('x')"/></unknown><xsl:catch><e><xsl:value-of select="$err:code"/></e></xsl:catch></xsl:try>
      <xsl:try><space><xsl:value-of select="current-merge-group(' a ')"/></space><xsl:catch><e><xsl:value-of select="$err:code"/></e></xsl:catch></xsl:try>
      <xsl:try><each><xsl:value-of select="for-each(1 to 2, function($x) { $x + count(current-merge-group()) })"/></each><xsl:catch><e><xsl:value-of select="$err:code"/></e></xsl:catch></xsl:try>
    </g>
  </xsl:merge-action>
</xsl:merge>
</out>
</xsl:template>
</xsl:stylesheet>
