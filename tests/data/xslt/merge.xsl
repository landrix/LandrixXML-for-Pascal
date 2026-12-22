<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="xs f err">
<!-- xsl:merge without streaming: the documents of for-each-source (relative
     to the static base URI) as anchor items, the groups in the order of
     the merge keys, position() and last() in xsl:merge-action, its
     context item, current-merge-key(), current-merge-group() with and
     without a name; streamable="yes" changes nothing (no snapshots: the
     other nodes of the document are there, and last() is the number of
     groups); an xsl:merge without items; xsl:fallback is ignored -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:template match="/">
<out>
<xsl:merge>
  <xsl:merge-source name="logs" for-each-source="'_merge-a.xml', xs:anyURI('_merge-b.xml')" select="log/e">
    <xsl:merge-key select="xs:integer(@k)"/>
  </xsl:merge-source>
  <xsl:merge-source name="extra" select="3, 4">
    <xsl:merge-key select="."/>
  </xsl:merge-source>
  <xsl:merge-action>
    <g k="{current-merge-key()}" pos="{position()}" last="{last()}" n="{count(current-merge-group())}"
      logs="{current-merge-group('logs')/@t}" extra="{current-merge-group('extra')}"
      first="{if (. instance of node()) then @t else .}"
      all="{current-merge-group() ! (if (. instance of node()) then string(@t) else string(.))}"
      integer="{current-merge-key() instance of xs:integer}"/>
  </xsl:merge-action>
  <xsl:fallback><never/></xsl:fallback>
</xsl:merge>
<streamable>
  <xsl:merge>
    <xsl:merge-source for-each-source="'_merge-a.xml'" select="log/e" streamable="yes">
      <xsl:merge-key select="xs:integer(@k)"/>
    </xsl:merge-source>
    <xsl:merge-action>
      <g k="{current-merge-key()}" last="{last()}" h="{/log/h}" before="{count(preceding-sibling::e)}"
        ancestors="{count(ancestor::*)}"/>
    </xsl:merge-action>
  </xsl:merge>
</streamable>
<empty>
  <xsl:merge>
    <xsl:merge-source select="()"><xsl:merge-key select="."/></xsl:merge-source>
    <xsl:merge-source for-each-item="()" select="1"><xsl:merge-key select="."/></xsl:merge-source>
    <xsl:merge-source for-each-source="()" select="1"><xsl:merge-key select="."/></xsl:merge-source>
    <xsl:merge-action><never/></xsl:merge-action>
  </xsl:merge>
</empty>
</out>
</xsl:template>
</xsl:stylesheet>
