<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="xs f err">
<!-- xsl:merge-source streamable="yes" (XSLT 3.0 15.4): the items of
     select are snapshots, also without streaming. The merge keys and the
     xsl:merge-action see a node with its ancestors and their attributes
     (the merge key of "days" reads the parent's attribute), but not the
     other nodes of the document (h, the siblings); the snapshots are new
     nodes with the accumulator values of their originals (18.2.10);
     atomic values stay as they are; streamable="no" gives the nodes
     themselves (Saxon difference merge-streamable-snapshot: Saxon HE
     gives the nodes themselves with streamable="yes" too; our result in
     merge-streamable.ours) -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:accumulator name="n" initial-value="0"><xsl:accumulator-rule match="e" select="$value + 1"/></xsl:accumulator>
<xsl:accumulator name="h" initial-value="''"><xsl:accumulator-rule match="h" select="string(.)"/></xsl:accumulator>
<xsl:variable name="days"><days><day d="20"><e k="3"/><e k="1"/></day><day d="10"><e k="2"/></day></days></xsl:variable>
<xsl:template match="/">
<out>
<snapshots>
  <xsl:merge>
    <xsl:merge-source name="a" for-each-source="'_merge-a.xml'" select="log/e" streamable="yes"
      use-accumulators="#all">
      <xsl:merge-key select="xs:integer(@k)"/>
    </xsl:merge-source>
    <xsl:merge-action>
      <g k="{current-merge-key()}" last="{last()}" h="{/log/h}" before="{count(preceding-sibling::e)}"
        ancestors="{count(ancestor::*)}" root="{name(/*)}" t="{current-merge-group()/@t}"
        siblings="{count(current-merge-group('a')/../e)}" same="{. is current-merge-group()[1]}"
        original="{some $e in doc('_merge-a.xml')/log/e satisfies $e is .}"
        n="{current-merge-group()/accumulator-before('n')}" header="{accumulator-before('h')}"/>
    </xsl:merge-action>
  </xsl:merge>
</snapshots>
<keys>
  <xsl:merge>
    <xsl:merge-source for-each-item="$days" select="days/day/e" streamable="yes" sort-before-merge="yes">
      <xsl:merge-key select="xs:integer(../@d) + xs:integer(@k)"/>
    </xsl:merge-source>
    <xsl:merge-source select="12, 21" streamable="yes">
      <xsl:merge-key select="."/>
    </xsl:merge-source>
    <xsl:merge-action>
      <g k="{current-merge-key()}" n="{count(current-merge-group())}" days="{count(/days/day)}"
        integer="{current-merge-group()[last()] instance of xs:integer}"/>
    </xsl:merge-action>
  </xsl:merge>
</keys>
<not-streamable>
  <xsl:merge>
    <xsl:merge-source for-each-source="'_merge-a.xml'" select="log/e" streamable="no">
      <xsl:merge-key select="xs:integer(@k)"/>
    </xsl:merge-source>
    <xsl:merge-action>
      <g k="{current-merge-key()}" h="{/log/h}" before="{count(preceding-sibling::e)}"/>
    </xsl:merge-action>
  </xsl:merge>
</not-streamable>
</out>
</xsl:template>
</xsl:stylesheet>
