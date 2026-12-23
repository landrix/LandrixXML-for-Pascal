<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="xs f err">
<!-- current-merge-key() (XSLT 3.0 15.6.2): the merge key of the first
     item of the group after atomization and casting of xs:untypedAtomic
     to xs:string; other types stay, and data-type="number" does not
     convert the value (Saxon difference merge-key-string: Saxon gives
     xs:untypedAtomic; our result in merge-key-string.ours) -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:function name="f:types">
  <xsl:param name="v"/>
  <xsl:sequence select="$v ! (if (. instance of xs:untypedAtomic) then 'untyped' else if (. instance of
    xs:string) then 'string' else if (. instance of xs:integer) then 'integer' else if (. instance of
    xs:double) then 'double' else 'other')"/>
</xsl:function>
<xsl:template match="/">
<out>
<text>
  <xsl:merge>
    <xsl:merge-source name="x" select="doc('_merge-a.xml')/log/e">
      <xsl:merge-key select="@k"/>
      <xsl:merge-key select="xs:integer(@k)"/>
    </xsl:merge-source>
    <xsl:merge-source select="'5', '7'">
      <xsl:merge-key select="."/>
      <xsl:merge-key select="xs:integer(.)"/>
    </xsl:merge-source>
    <xsl:merge-action>
      <g k="{current-merge-key()}" n="{count(current-merge-group())}" types="{f:types(current-merge-key())}"/>
    </xsl:merge-action>
  </xsl:merge>
</text>
<number>
  <xsl:merge>
    <xsl:merge-source select="doc('_merge-a.xml')/log/e">
      <xsl:merge-key select="@k" data-type="number"/>
    </xsl:merge-source>
    <xsl:merge-source select="2, 5e0">
      <xsl:merge-key select="." data-type="number"/>
    </xsl:merge-source>
    <xsl:merge-action>
      <g k="{current-merge-key()}" n="{count(current-merge-group())}" types="{f:types(current-merge-key())}"/>
    </xsl:merge-action>
  </xsl:merge>
</number>
<element>
  <xsl:merge>
    <xsl:merge-source select="doc('_merge-a.xml')/log/h">
      <xsl:merge-key select="."/>
    </xsl:merge-source>
    <xsl:merge-action>
      <g k="{current-merge-key()}" types="{f:types(current-merge-key())}"/>
    </xsl:merge-action>
  </xsl:merge>
</element>
</out>
</xsl:template>
</xsl:stylesheet>
